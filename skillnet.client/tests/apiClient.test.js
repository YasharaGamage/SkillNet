import test from 'node:test';
import assert from 'node:assert/strict';
import { apiFetch, apiRequest } from '../src/api/apiClient.js';

const store = new Map();
globalThis.localStorage = { getItem: key => store.get(key) ?? null, setItem: (key, value) => store.set(key, value), removeItem: key => store.delete(key) };
const json = (data, status = 200) => new Response(JSON.stringify(data), { status, headers: { 'Content-Type': 'application/json' } });

test('legacy and JSON requests both attach bearer tokens', async () => {
    store.clear(); store.set('token', 'access');
    globalThis.fetch = async (url, options) => {
        assert.equal(url, '/api/user');
        assert.equal(options.headers.get('Authorization'), 'Bearer access');
        return json([]);
    };
    await apiFetch('/api/user');
    assert.deepEqual((await apiRequest('/api/user')).data, []);
});

test('concurrent unauthorized requests share one refresh and retry with new bearer token', async () => {
    store.clear(); store.set('token', 'expired'); store.set('refreshToken', 'refresh');
    let refreshes = 0;
    globalThis.fetch = async (url, options) => {
        if (url.endsWith('/refresh-token')) {
            refreshes++;
            await new Promise(resolve => setTimeout(resolve, 10));
            return json({ token: 'new-access', refreshToken: 'new-refresh' });
        }
        return options.headers.get('Authorization') === 'Bearer new-access' ? json([]) : json({}, 401);
    };
    await Promise.all([apiFetch('/api/user'), apiFetch('/api/organization')]);
    assert.equal(refreshes, 1);
    assert.equal(store.get('refreshToken'), 'new-refresh');
});

test('failed refresh clears credentials; forbidden responses do not refresh', async () => {
    store.clear(); store.set('token', 'expired'); store.set('refreshToken', 'refresh');
    globalThis.fetch = async () => json({}, 401);
    await assert.rejects(apiFetch('/api/user'), error => error.status === 401);
    assert.equal(store.size, 0);
    store.set('token', 'valid');
    let count = 0;
    globalThis.fetch = async () => { count++; return json({}, 403); };
    await assert.rejects(apiFetch('/api/user'), error => error.status === 403);
    assert.equal(count, 1);
    assert.equal(store.get('token'), 'valid');
});
