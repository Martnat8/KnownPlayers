import assert from 'node:assert/strict';
import { mkdtemp, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { test } from 'node:test';
import { uploadCurseForge } from './upload-curseforge.mjs';
import { CURSEFORGE_CHANGELOG } from './version.mjs';

const tag = 'v1.2.3';
const zipName = `KnownPlayers-${tag}.zip`;
const zip = Buffer.from([0x50, 0x4b, 0xff, 0x00]);
const changelog = '- Open "linked" items from chat bubbles.\n- Fix NPC Lists opening blank.';
const credentials = { projectId: '12345', token: 'synthetic-token' };

async function artifact(t) {
  const directory = await mkdtemp(join(tmpdir(), 'knownplayers-curseforge-'));
  t.after(() => rm(directory, { recursive: true, force: true }));
  await writeFile(join(directory, zipName), zip);
  await writeFile(join(directory, CURSEFORGE_CHANGELOG),
    `# CurseForge changelog\n\n## [Unreleased]\n\n- Next release.\n\n## [1.2.3] - 2026-12-05\n\n${changelog}\n\n## [1.2.2]\n\n- Previous release.\n`);
  await writeFile(join(directory, 'CHANGELOG.md'), '# Changelog\n\n- Internal GitHub notes.\n');
  return directory;
}

test('uploads the ZIP and only the matching release bullets for the Forever game version', async (t) => {
  const directory = await artifact(t);
  const requests = [];
  const request = async (url, options) => {
    requests.push(new Request(url, options));
    if (requests.length === 1) {
      return Response.json([{ id: 10, name: '1.14.4' }, { id: 42, name: '1.60.1' }]);
    }
    return Response.json({ id: 5678 });
  };

  assert.equal(await uploadCurseForge(tag, directory, credentials, request), 5678);
  assert.equal(requests.length, 2);
  const [lookup, submit] = requests;
  assert.equal(lookup.url, 'https://wow.curseforge.com/api/game/versions');
  assert.equal(lookup.method, 'GET');
  assert.equal(submit.url, 'https://wow.curseforge.com/api/projects/12345/upload-file');
  assert.equal(submit.method, 'POST');
  for (const entry of requests) {
    assert.equal(entry.headers.get('x-api-token'), credentials.token);
    assert.equal(entry.redirect, 'error');
  }
  const form = await submit.formData();
  assert.deepEqual(JSON.parse(form.get('metadata')), {
    displayName: 'KnownPlayers v1.2.3',
    releaseType: 'release',
    changelog,
    changelogType: 'markdown',
    gameVersions: [42],
    relations: { projects: [{ slug: 'questiedb', type: 'optionalDependency' }] },
  });
  const file = form.get('file');
  assert.equal(file.name, zipName);
  assert.equal(file.type, 'application/zip');
  assert.deepEqual(Buffer.from(await file.arrayBuffer()), zip);
});

test('rejects prereleases and missing configuration before any API request', async () => {
  const unexpected = () => assert.fail('unexpected network request');
  await assert.rejects(uploadCurseForge('v1.2.3b4', '.', credentials, unexpected), /production release tag/);
  await assert.rejects(uploadCurseForge(tag, '.', { ...credentials, projectId: '12/34' }, unexpected), /CF_PROJECT_ID/);
  await assert.rejects(uploadCurseForge(tag, '.', { projectId: '12345' }, unexpected), /CF_API_TOKEN/);
});

test('requires CurseForge notes for the uploaded version before contacting the API', async (t) => {
  const directory = await artifact(t);
  const unexpected = () => assert.fail('unexpected network request');
  await assert.rejects(uploadCurseForge('v1.2.4', directory, credentials, unexpected), { code: 'ENOENT' });
  await writeFile(join(directory, 'KnownPlayers-v1.2.4.zip'), zip);
  await assert.rejects(uploadCurseForge('v1.2.4', directory, credentials, unexpected), /exactly one \[1\.2\.4\] section/);
});

test('does not submit without exactly one valid Forever game version', async (t) => {
  const directory = await artifact(t);
  for (const versions of [
    [{ id: 42, name: '1.14.4' }],
    [{ id: 42, name: '1.60.1' }, { id: 43, name: '1.60.1' }],
    [{ id: null, name: '1.60.1' }],
  ]) {
    await assert.rejects(uploadCurseForge(tag, directory, credentials, async (_, options) => {
      assert.equal(options.method, undefined);
      return Response.json(versions);
    }), /game version for WoW Forever/);
  }
});

test('does not retry or report success on an ambiguous upload result', async (t) => {
  const directory = await artifact(t);
  for (const outcome of [
    () => { throw new Error('synthetic network failure'); },
    () => new Response(null, { status: 502 }),
    () => Response.json({ message: 'no file ID' }),
  ]) {
    let attempts = 0;
    await assert.rejects(uploadCurseForge(tag, directory, credentials, async (_, options) => {
      if (options.method !== 'POST') return Response.json([{ id: 42, name: '1.60.1' }]);
      attempts++;
      return outcome();
    }), /Check the CurseForge Files dashboard before retrying/);
    assert.equal(attempts, 1);
  }
});
