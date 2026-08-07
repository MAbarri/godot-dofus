/**
 * fs-store.js — Shared IndexedDB-backed FileSystemDirectoryHandle persistence.
 *
 * Usage (from any tool):
 *   import { getProjectRoot, setProjectRoot, getSubDir } from "../shared/fs-store.js";
 *
 * Flow:
 *   1. On first ever use:  call pickProjectRoot() → user browses to the repo root once.
 *   2. On subsequent loads: getProjectRoot() returns the stored handle; call
 *      ensurePermission() to re-verify (single lightweight browser prompt, no re-browsing).
 *   3. Call getSubDir(root, "data/models/world/spells") to navigate to any subfolder.
 */

const DB_NAME    = "godot-tactics-tools";
const DB_VERSION = 1;
const STORE_NAME = "handles";
const ROOT_KEY   = "project-root";

// ─────────────────────────────────────────────────────────────────────────────
// IndexedDB helpers
// ─────────────────────────────────────────────────────────────────────────────

function openDB() {
  return new Promise((resolve, reject) => {
    const req = indexedDB.open(DB_NAME, DB_VERSION);
    req.onupgradeneeded = (e) => {
      e.target.result.createObjectStore(STORE_NAME);
    };
    req.onsuccess = (e) => resolve(e.target.result);
    req.onerror   = (e) => reject(e.target.error);
  });
}

async function idbGet(key) {
  const db = await openDB();
  return new Promise((resolve, reject) => {
    const tx  = db.transaction(STORE_NAME, "readonly");
    const req = tx.objectStore(STORE_NAME).get(key);
    req.onsuccess = () => resolve(req.result ?? null);
    req.onerror   = () => reject(req.error);
  });
}

async function idbSet(key, value) {
  const db = await openDB();
  return new Promise((resolve, reject) => {
    const tx  = db.transaction(STORE_NAME, "readwrite");
    tx.objectStore(STORE_NAME).put(value, key);
    tx.oncomplete = () => resolve();
    tx.onerror    = () => reject(tx.error);
  });
}

async function idbDelete(key) {
  const db = await openDB();
  return new Promise((resolve, reject) => {
    const tx  = db.transaction(STORE_NAME, "readwrite");
    tx.objectStore(STORE_NAME).delete(key);
    tx.oncomplete = () => resolve();
    tx.onerror    = () => reject(tx.error);
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// Public API
// ─────────────────────────────────────────────────────────────────────────────

/**
 * Returns the stored project-root FileSystemDirectoryHandle, or null if none.
 * Does NOT verify permission — call ensurePermission() before any file I/O.
 */
export async function getProjectRoot() {
  return idbGet(ROOT_KEY);
}

/**
 * Stores a FileSystemDirectoryHandle as the project root.
 */
export async function setProjectRoot(handle) {
  await idbSet(ROOT_KEY, handle);
}

/**
 * Clears the stored project root (e.g. "Change Folder…" action).
 */
export async function clearProjectRoot() {
  await idbDelete(ROOT_KEY);
}

/**
 * Prompts the user to pick the project root folder (required on first use or
 * after permission is revoked).  Stores the result and returns it.
 * @returns {Promise<FileSystemDirectoryHandle>}
 */
export async function pickProjectRoot() {
  const handle = await window.showDirectoryPicker({ mode: "readwrite" });
  await setProjectRoot(handle);
  return handle;
}

/**
 * Ensures read-write permission on the given handle.
 * - If already granted: resolves immediately (no UI prompt).
 * - If "prompt" state: opens the lightweight browser permission prompt.
 * - If denied: returns false.
 * @param {FileSystemDirectoryHandle} handle
 * @returns {Promise<boolean>} true if permission was granted
 */
export async function ensurePermission(handle) {
  const opts = { mode: "readwrite" };
  const state = await handle.queryPermission(opts);
  if (state === "granted") return true;
  const result = await handle.requestPermission(opts);
  return result === "granted";
}

/**
 * Navigates from a root handle to a nested subfolder by path segments.
 * Example: getSubDir(root, "data/models/world/spells")
 * @param {FileSystemDirectoryHandle} root
 * @param {string} subPath  — forward-slash separated, no leading slash
 * @returns {Promise<FileSystemDirectoryHandle>}
 */
export async function getSubDir(root, subPath) {
  const parts = subPath.split("/").filter(Boolean);
  let dir = root;
  for (const part of parts) {
    dir = await dir.getDirectoryHandle(part, { create: false });
  }
  return dir;
}

/**
 * Converts a Godot `res://` path to a blob: URL by reading the file through
 * the stored project-root FileSystemDirectoryHandle.
 *
 * Returns null (never throws) if the root handle is absent, permission is
 * denied, or the file doesn't exist — callers can treat null as "no preview".
 *
 * @param {string} resPath  e.g. "res://assets/textures/ui/icons/spells/foo.png"
 * @returns {Promise<string|null>}
 */
export async function resPathToBlobUrl(resPath) {
  if (!resPath || !resPath.startsWith("res://")) return null;
  try {
    const root = await getProjectRoot();
    if (!root) return null;
    // Strip "res://" → relative path segments
    const relPath = resPath.slice("res://".length);
    const parts   = relPath.split("/").filter(Boolean);
    let dir = root;
    for (const part of parts.slice(0, -1)) {
      dir = await dir.getDirectoryHandle(part, { create: false });
    }
    const fileHandle = await dir.getFileHandle(parts[parts.length - 1], { create: false });
    const file = await fileHandle.getFile();
    return URL.createObjectURL(file);
  } catch (_) {
    return null;
  }
}

/**
 * Convenience: get project root from storage, verify permission, and
 * navigate to a subfolder — all in one call.
 *
 * Returns { root, dir } on success, or throws with a descriptive
 * message so callers can surface the right UX (first-time pick vs. re-auth).
 *
 * NOTE: `requestPermission()` requires a user-gesture context (click handler).
 * Calling this from a page-load callback (no gesture) will fail in strict
 * browsers — use it inside click handlers for reliable behaviour.
 *
 * @param {string} subPath
 * @returns {Promise<{ root: FileSystemDirectoryHandle, dir: FileSystemDirectoryHandle }>}
 */
export async function getReadyDir(subPath) {
  let root = await getProjectRoot();
  if (!root) throw new Error("NO_ROOT");

  const ok = await ensurePermission(root);
  if (!ok) throw new Error("PERMISSION_DENIED");

  const dir = await getSubDir(root, subPath);
  return { root, dir };
}

/**
 * Smart load — to be called from a click handler (user-gesture context).
 *
 * 1. If a project-root handle is already stored AND permission can be
 *    re-confirmed (at most a single lightweight browser prompt, no browsing),
 *    reuses the stored handle and navigates to `subPath`.
 * 2. If no handle is stored, OR the stored handle is stale / the subfolder is
 *    no longer accessible (repo moved, renamed, etc.), falls back to a full
 *    `showDirectoryPicker()` so the user can browse to the repo root again.
 *
 * Callers should NOT call `pickProjectRoot()` directly — use this instead.
 *
 * @param {string} subPath  forward-slash path relative to repo root
 * @returns {Promise<{ root: FileSystemDirectoryHandle, dir: FileSystemDirectoryHandle }>}
 */
export async function getOrPickReadyDir(subPath) {
  const root = await getProjectRoot();

  if (root) {
    try {
      const ok = await ensurePermission(root);
      if (ok) {
        const dir = await getSubDir(root, subPath);
        return { root, dir };
      }
      // Permission hard-denied — fall through to fresh pick
    } catch (_) {
      // Stored handle is stale or subPath not found — clear it and fall through
      await clearProjectRoot();
    }
  }

  // No stored handle or stale — ask the user to browse once
  const newRoot = await pickProjectRoot(); // stores to IndexedDB automatically

  // Validate that the picked folder actually contains the expected subPath
  // before storing, so we surface a clear error rather than a cryptic DOMException
  try {
    const dir = await getSubDir(newRoot, subPath);
    return { root: newRoot, dir };
  } catch (_) {
    // Wrong folder picked — clear the stored handle so the next click
    // shows the picker again rather than hitting the same stale handle
    await clearProjectRoot();
    const firstSegment = subPath.split("/")[0];
    throw new Error(
      `Wrong folder selected. Please pick the top-level project folder ` +
      `(the one whose direct contents include "${firstSegment}/", "tools/", "assets/" and "project.godot").`
    );
  }
}
