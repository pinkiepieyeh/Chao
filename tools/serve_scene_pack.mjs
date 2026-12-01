// Serves a built scene pack locally so the game can be tested without uploading anything:
//
//   node tools/serve_scene_pack.mjs [folder] [--port 8765] [--rate 400]
//
// then start the game with CHAO_SCENE_PACK_URL=http://127.0.0.1:8765/ . --rate limits the speed in KB/s, to watch
// the download progress. Only files named <sha256>.<ext> directly in the folder are served.
import fs from "node:fs";
import http from "node:http";
import path from "node:path";
import { fileURLToPath } from "node:url";

const args = process.argv.slice(2);
const option = (name, fallback) => { const i = args.indexOf(name); return i >= 0 ? args.splice(i, 2)[1] : fallback; };
const port = Number(option("--port", 8765));
const rate = Number(option("--rate", 0)) * 1024;
const repo = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const folder = path.resolve(args[0] ?? path.join(repo, "build", "scene-pack"));
const types = { webp: "image/webp", ogg: "audio/ogg" };

http.createServer((request, response) => {
	const name = decodeURIComponent(new URL(request.url, "http://local").pathname.slice(1));
	const match = /^[0-9a-f]{64}\.(webp|ogg)$/.exec(name);
	const file = match && path.join(folder, name);
	if (!file || !fs.existsSync(file)) {
		response.writeHead(404).end();
		console.log(`404 ${name}`);
		return;
	}
	const bytes = fs.readFileSync(file);
	response.writeHead(200, { "Content-Type": types[match[1]], "Content-Length": bytes.length });
	console.log(`200 ${name} ${bytes.length}`);
	if (!rate) return response.end(bytes);
	let offset = 0;
	const chunk = Math.max(1024, Math.floor(rate / 10));
	const timer = setInterval(() => {
		if (response.destroyed) return clearInterval(timer);
		response.write(bytes.subarray(offset, offset + chunk));
		offset += chunk;
		if (offset >= bytes.length) { clearInterval(timer); response.end(); }
	}, 100);
}).listen(port, "127.0.0.1", () => console.log(`scene pack: ${folder} at http://127.0.0.1:${port}/${rate ? ` (${rate / 1024} KB/s)` : ""}`));
