const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs/promises');
const os = require('node:os');
const path = require('node:path');
const cache = require('../msgraph/cache-plugin');

test('a fresh volume completes cache initialization and survives a restart', { timeout: 3000 }, async t => {
  const dir = await fs.mkdtemp(path.join(os.tmpdir(), 'meeteasier-'));
  t.after(() => fs.rm(dir, { recursive: true, force: true }));
  const file = path.join(dir, 'cache.json');
  const plugin = cache(file);
  await plugin.beforeCacheAccess({ tokenCache: { serialize: () => '{}' } });
  await plugin.afterCacheAccess({ cacheHasChanged: true, tokenCache: { serialize: () => '{"saved":true}' } });
  let loaded;
  await cache(file).beforeCacheAccess({ tokenCache: { deserialize: data => { loaded = JSON.parse(data); } } });
  assert.deepEqual(loaded, { saved: true });
});
