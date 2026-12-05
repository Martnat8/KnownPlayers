#!/usr/bin/env node
import { readFile } from 'node:fs/promises';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';
import { CURSEFORGE_CHANGELOG, curseForgeNotes, parseVersion } from './version.mjs';

const API = 'https://wow.curseforge.com/api';
const FOREVER_GAME_VERSION = '1.60.1';
const CHECK_BEFORE_RETRY = 'Check the CurseForge Files dashboard before retrying.';

export async function uploadCurseForge(tag, directory, { projectId, token }, request = fetch) {
  if (!tag?.startsWith('v') || parseVersion(tag.slice(1)).beta !== null) {
    throw new Error('CurseForge uploads require a production release tag.');
  }
  if (!/^[1-9]\d*$/.test(projectId ?? '')) throw new Error('Set CF_PROJECT_ID to the numeric CurseForge project ID.');
  if (!token?.trim()) throw new Error('Set the CF_API_TOKEN Actions secret.');

  const filename = `KnownPlayers-${tag}.zip`;
  const [zip, publicNotes] = await Promise.all([
    readFile(join(directory, filename)),
    readFile(join(directory, CURSEFORGE_CHANGELOG), 'utf8'),
  ]);
  if (zip.length === 0) throw new Error('The release ZIP must be nonempty.');
  const changelog = curseForgeNotes(publicNotes, tag.slice(1));

  const options = { headers: { 'X-Api-Token': token }, redirect: 'error' };
  const versions = await request(`${API}/game/versions`, { ...options, signal: AbortSignal.timeout(30_000) });
  if (!versions.ok) throw new Error(`CurseForge game-version lookup failed (HTTP ${versions.status}).`);
  const entries = await versions.json();
  const matches = Array.isArray(entries) ? entries.filter((entry) => entry?.name === FOREVER_GAME_VERSION) : [];
  const gameVersion = matches[0]?.id;
  if (matches.length !== 1 || !Number.isSafeInteger(gameVersion) || gameVersion <= 0) {
    throw new Error(`Could not identify the CurseForge game version for WoW Forever ${FOREVER_GAME_VERSION}.`);
  }

  const form = new FormData();
  form.set('metadata', JSON.stringify({
    displayName: `KnownPlayers ${tag}`,
    releaseType: 'release',
    changelog,
    changelogType: 'markdown',
    gameVersions: [gameVersion],
    relations: { projects: [{ slug: 'questiedb', type: 'optionalDependency' }] },
  }));
  form.set('file', new Blob([zip], { type: 'application/zip' }), filename);

  // A timeout can occur after CurseForge accepts the file. Submit only once per attempt.
  let response;
  try {
    response = await request(`${API}/projects/${projectId}/upload-file`, {
      ...options, method: 'POST', body: form, signal: AbortSignal.timeout(120_000),
    });
  } catch {
    throw new Error(`CurseForge upload did not return a response. ${CHECK_BEFORE_RETRY}`);
  }
  if (!response.ok) throw new Error(`CurseForge upload returned HTTP ${response.status}. ${CHECK_BEFORE_RETRY}`);
  const result = await response.json().catch(() => null);
  if (!Number.isSafeInteger(result?.id) || result.id <= 0) {
    throw new Error(`CurseForge upload did not return a file ID. ${CHECK_BEFORE_RETRY}`);
  }
  return result.id;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const [tag, directory, ...extra] = process.argv.slice(2);
  try {
    if (!tag || !directory || extra.length) {
      throw new Error('Usage: node scripts/upload-curseforge.mjs vMAJOR.MINOR.PATCH <artifact-directory>');
    }
    const id = await uploadCurseForge(tag, directory, {
      projectId: process.env.CF_PROJECT_ID,
      token: process.env.CF_API_TOKEN,
    });
    console.log(`CurseForge accepted ${tag} as file ${id}.`);
  } catch (error) {
    console.error(error.message);
    process.exitCode = 1;
  }
}
