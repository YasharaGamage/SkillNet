using System.IdentityModel.Tokens.Jwt;
using System.Security.Claims;
using System.Security.Cryptography;
using System.Text;
using Microsoft.Data.SqlClient;
using Microsoft.Extensions.Configuration;
using Microsoft.IdentityModel.Tokens;

namespace SkillNet.Application.Services
{
    public interface IJwtTokenService
    {
        string GenerateAccessToken(string email, List<string> roles, string refreshToken);
        string GenerateRefreshToken(int userId, string passwordHash);
        (int UserId, string Token)? RotateRefreshToken(string refreshToken);
        void RevokeRefreshToken(string refreshToken);
        bool IsSessionActive(string email, string session);
    }

    public class JwtTokenService(IConfiguration config) : IJwtTokenService
    {
        private readonly IConfiguration _config = config;
        private readonly string _connectionString = config.GetConnectionString("DefaultConnection")!;

        public string GenerateAccessToken(string email, List<string> roles, string refreshToken)
        {
            var claims = new List<Claim>
            {
                new(ClaimTypes.Name, email),
                new(JwtRegisteredClaimNames.Sub, email),
                new("sid", HashToken(refreshToken)),
                new(JwtRegisteredClaimNames.Jti, Guid.NewGuid().ToString())
            };

            foreach (var role in roles)
            {
                claims.Add(new Claim(ClaimTypes.Role, role));
            }

            var key = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(_config["Jwt:Key"]!));
            var creds = new SigningCredentials(key, SecurityAlgorithms.HmacSha256);

            var token = new JwtSecurityToken(
                issuer: _config["Jwt:Issuer"],
                audience: _config["Jwt:Audience"],
                claims: claims,
                expires: DateTime.UtcNow.AddMinutes(15),
                signingCredentials: creds
            );

            return new JwtSecurityTokenHandler().WriteToken(token);
        }

        public string GenerateRefreshToken(int userId, string passwordHash)
        {
            var randomNumber = new byte[64];
            using var rng = RandomNumberGenerator.Create();
            rng.GetBytes(randomNumber);
            string tokenString = Convert.ToBase64String(randomNumber);

            using var conn = new SqlConnection(_connectionString);
            conn.Open();
            const string query = "INSERT INTO RefreshTokens (UserID, Token, ExpiresAt) SELECT UserID, @Token, @ExpiresAt FROM Users WITH (UPDLOCK, HOLDLOCK) WHERE UserID = @UserID AND PasswordHash = @PasswordHash AND Status = 'Active'";
            using var cmd = new SqlCommand(query, conn);
            cmd.Parameters.AddWithValue("@UserID", userId);
            cmd.Parameters.AddWithValue("@PasswordHash", passwordHash);
            cmd.Parameters.AddWithValue("@Token", HashToken(tokenString));
            cmd.Parameters.AddWithValue("@ExpiresAt", DateTime.UtcNow.AddDays(7));
            if (cmd.ExecuteNonQuery() != 1) throw new UnauthorizedAccessException("Account changed during login. Sign in again.");

            return tokenString;
        }

        public (int UserId, string Token)? RotateRefreshToken(string refreshToken)
        {
            using var conn = new SqlConnection(_connectionString);
            conn.Open();
            var hash = HashToken(refreshToken);
            // Resolve the owner before taking write locks; then lock Users before RefreshTokens,
            // matching password reset's lock order. Recheck the credential under the transaction.
            using var owner = new SqlCommand("SELECT UserID FROM RefreshTokens WHERE Token = @Token", conn);
            owner.Parameters.AddWithValue("@Token", hash);
            if (owner.ExecuteScalar() is not int userId) return null;
            using var transaction = conn.BeginTransaction();
            using var active = new SqlCommand("SELECT UserID FROM Users WITH (UPDLOCK, HOLDLOCK) WHERE UserID = @UserID AND Status = 'Active'", conn, transaction);
            active.Parameters.AddWithValue("@UserID", userId);
            if (active.ExecuteScalar() == null) { transaction.Rollback(); return null; }
            using var consume = new SqlCommand("UPDATE RefreshTokens SET IsRevoked = 1 WHERE Token = @Token AND UserID = @UserID AND IsRevoked = 0 AND ExpiresAt > SYSUTCDATETIME()", conn, transaction);
            consume.Parameters.AddWithValue("@Token", hash);
            consume.Parameters.AddWithValue("@UserID", userId);
            if (consume.ExecuteNonQuery() != 1) { transaction.Rollback(); return null; }
            var newToken = Convert.ToBase64String(RandomNumberGenerator.GetBytes(64));
            using var insert = new SqlCommand("INSERT INTO RefreshTokens (UserID, Token, ExpiresAt) VALUES (@UserID, @Token, @ExpiresAt)", conn, transaction);
            insert.Parameters.AddWithValue("@UserID", userId);
            insert.Parameters.AddWithValue("@Token", HashToken(newToken));
            insert.Parameters.AddWithValue("@ExpiresAt", DateTime.UtcNow.AddDays(7));
            insert.ExecuteNonQuery();
            transaction.Commit();
            return (userId, newToken);
        }
        public static string HashToken(string token) => Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(token)));

        public bool IsSessionActive(string email, string session)
        {
            using var conn = new SqlConnection(_connectionString);
            conn.Open();
            using var cmd = new SqlCommand("SELECT COUNT(*) FROM RefreshTokens rt JOIN Users u ON u.UserID = rt.UserID WHERE u.Email = @Email AND u.Status = 'Active' AND rt.Token = @Session AND rt.IsRevoked = 0 AND rt.ExpiresAt > SYSUTCDATETIME()", conn);
            cmd.Parameters.AddWithValue("@Email", email);
            cmd.Parameters.AddWithValue("@Session", session);
            return (int)cmd.ExecuteScalar()! == 1;
        }
        public void RevokeRefreshToken(string refreshToken)
        {
            using var conn = new SqlConnection(_connectionString);
            conn.Open();
            const string query = "UPDATE RefreshTokens SET IsRevoked = 1 WHERE Token = @Token";
            using var cmd = new SqlCommand(query, conn);
            cmd.Parameters.AddWithValue("@Token", HashToken(refreshToken));
            cmd.ExecuteNonQuery();
        }
    }
}
