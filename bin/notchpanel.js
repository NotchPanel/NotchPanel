#!/usr/bin/env node
"use strict";

const { execFileSync } = require("child_process");
const fs = require("fs");
const https = require("https");
const os = require("os");
const path = require("path");

// Official app release. A package patch does not ship a new zip.
const version = "1.4.1";
const asset = `NotchPanel-${version}.zip`;
const releaseURL = `https://github.com/NotchPanel/NotchPanel/releases/download/v${version}/${asset}`;

function fail(message) {
  console.error(message);
  process.exit(1);
}

function download(url, destination) {
  return new Promise((resolve, reject) => {
    const request = https.get(url, (response) => {
      const status = response.statusCode || 0;
      if (status >= 300 && status < 400 && response.headers.location) {
        response.resume();
        resolve(download(response.headers.location, destination));
        return;
      }
      if (status !== 200) {
        response.resume();
        reject(new Error(`Could not download NotchPanel (${status}).`));
        return;
      }
      const file = fs.createWriteStream(destination);
      response.pipe(file);
      file.on("finish", () => file.close(() => resolve()));
      file.on("error", reject);
    });
    request.on("error", reject);
  });
}

function writable(directory) {
  try {
    fs.accessSync(directory, fs.constants.W_OK);
    return true;
  } catch {
    return false;
  }
}

async function main() {
  if (process.platform !== "darwin") fail("NotchPanel runs on macOS.");
  if (process.arch !== "arm64") fail("This release is built for Apple silicon.");

  const applications = writable("/Applications")
    ? "/Applications"
    : path.join(os.homedir(), "Applications");
  fs.mkdirSync(applications, { recursive: true });

  const work = fs.mkdtempSync(path.join(os.tmpdir(), "notchpanel-"));
  const zipPath = path.join(work, asset);
  console.log(`Downloading NotchPanel ${version}…`);
  await download(releaseURL, zipPath);

  const unpacked = path.join(work, "unpacked");
  fs.mkdirSync(unpacked);
  execFileSync("ditto", ["-x", "-k", zipPath, unpacked], { stdio: "inherit" });

  const app = path.join(unpacked, "NotchPanel.app");
  if (!fs.existsSync(app)) fail("The release did not contain NotchPanel.app.");

  const target = path.join(applications, "NotchPanel.app");
  fs.rmSync(target, { recursive: true, force: true });
  execFileSync("ditto", [app, target]);
  try {
    execFileSync("xattr", ["-dr", "com.apple.quarantine", target]);
  } catch {
    // Quarantine is absent when the archive was created locally.
  }
  console.log(`Installed ${target}`);
  execFileSync("open", [target]);
}

main().catch((error) => fail(error.message));
