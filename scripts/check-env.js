import fs from "node:fs";
import path from "node:path";

function findOnPath(names) {
  const pathValue = process.env.PATH || "";
  const dirs = pathValue.split(path.delimiter).filter(Boolean);
  for (const dir of dirs) {
    for (const name of names) {
      const candidate = path.join(dir, name);
      if (fs.existsSync(candidate)) {
        return candidate;
      }
    }
  }
  return null;
}

const nodeVersion = process.version;
const npmPath = findOnPath(["npm.cmd", "npm.exe", "npm"]);
const ffmpegPath = findOnPath(["ffmpeg.exe", "ffmpeg"]);
const npmAgent = process.env.npm_config_user_agent || "";
const npmVersion = npmAgent.match(/npm\/([^\s]+)/)?.[1] || (npmPath ? "available" : null);
const ffmpegVersion = ffmpegPath?.match(/ffmpeg-([0-9.]+)/)?.[1] || (ffmpegPath ? "available" : null);

console.log("kana-ai-video-factory environment check");
console.log("----------------------------------------");
console.log(`Node.js : ${nodeVersion || "NOT FOUND"}`);
console.log(`npm     : ${npmVersion || "NOT FOUND"}${npmPath ? ` (${npmPath})` : ""}`);
console.log(`FFmpeg  : ${ffmpegVersion || "NOT FOUND"}${ffmpegPath ? ` (${ffmpegPath})` : ""}`);

if (!nodeVersion || !ffmpegPath) {
  console.log("");
  console.log("Install steps:");
  console.log("1. Install Node.js 22+ from https://nodejs.org/");
  console.log("2. Install FFmpeg from https://www.gyan.dev/ffmpeg/builds/");
  console.log("3. Add FFmpeg bin folder to PATH, then reopen PowerShell.");
  process.exitCode = 1;
}
