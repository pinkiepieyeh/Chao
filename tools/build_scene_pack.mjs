// Builds the optional home-scene pack (主界面场景包) from the source folder the maintainer keeps outside the repo.
//
//   node tools/build_scene_pack.mjs [source] [output]
//
// source: folder with 场景_<名称>.png and one sub-folder per song (<曲名>/<曲名>.mp3 and <曲名>.json); default
//         %USERPROFILE%/Desktop/song.
// output: where the pack files go; default build/scene-pack (ignored by git). Every file is named by its SHA-256,
//         like card art, so the game can verify what it downloads and the upload never needs renaming.
//
// Pictures become WebP (full size plus a 384×216 thumbnail), songs become Ogg Vorbis without cover art. The script
// rewrites assets/home_scenes/catalog.json (names, descriptions, song credits, ids and sizes); only that small JSON
// goes into the repo and the installer. Needs ffmpeg with libwebp and libvorbis on PATH.
import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";

const repo = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const source = path.resolve(process.argv[2] ?? path.join(os.homedir(), "Desktop", "song"));
const output = path.resolve(process.argv[3] ?? path.join(repo, "build", "scene-pack"));
const catalogPath = path.join(repo, "assets", "home_scenes", "catalog.json");

// id, scene name, description, song title as credited, song folder (null when the song is not in the source yet).
const SCENES = [
	["ark-shiye", "视野", "这里是罗德岛顶层甲板人员通道，你每日上班途中无比熟悉的景色。", "生命流", "生命流"],
	["ark-yemu", "夜幕", "你漫步在顶层甲板上，双月高挂天空，泰拉大地普通的一天就这样结束了。", "如我所见", null],
	["ark-yinyun", "阴云", "恶意浮现，暗流涌动，阴云之下的一切故事都很难有好的结局。", "Ghost Hunter", null],
	["ark-jiari", "假日", "抛弃一切忧虑，享受短暂的休憩，对很多人来说这都是一种奢望。", "Ready?", "Ready"],
	["ark-shangye", "商业", "欢迎来到重商之城，挣扎在财富与贪婪中，寻找立足之地。", "City", null],
	["ark-yandong", "严冬", "炉火，寒霜，风雪，人们乞求春日早至。", "Loneliness", null],
	["ark-shanyue", "山岳", "云峦烟树，无名古亭，传说有灵来居。这是泰拉大地上少见的景色。", "敬属春山", "敬属春山"],
	["ark-mihai", "秘海", "步履未及大地边界的人们，不知有海，更不知海洋的浩瀚。", "暗潮", "暗潮"],
	["ark-qingdian", "庆典", "绚烂的烟花在天际绽开，人们同时驻足，分享这一刻的喜悦。", "大柏墟", "大柏墟"],
	["ark-canyuan", "残垣", "空荡的舞台上，你依然听到了声音。是自然的交响，还是故者的残歌？", "征兆", "征兆"],
	["ark-biduan", "彼端", "风息与水流的尽头晨昏齐悬天际，此处在观测，此处在等待。", "海愿", "海愿"],
	["ark-chengkong", "澄空", "苦难不曾沾染这片天空，这里是不被战火波及之地，是千年和平的圣城。", "圣城日常", "圣城日常"],
	["ark-linye", "林野", "闭上眼吧，聆听植物们的声音。精灵说，那是它们在欢迎你。", "旅程", "旅程"],
	["ark-zuji", "足迹", "只是茫然时空之中的一处足迹。过去于斯折叠，未来自此展开。", "走过漫漫时空", "走过漫漫时空"],
	["ark-shifa", "始发", "亘古冰原的尽头，先驱者的起点，窥视未来的眼睛。", "主宰", "主宰"],
	["ark-xianyang", "显扬", "人们一般抱着两类追求到访这种地方，一类是财富，另一类则是名望的显扬。", "Translucent", "Translucent"],
	["ark-huapu", "花圃", "一片花圃，一种希望。我们航行已久，我们依然相信着鲜花终会开满大地。", "微茫", "微茫"],
	["ark-tiandu", "甜度", "这里的空气甜度无疑超标了。但生活已经很苦了，染上些甜美可爱的气息又有何不可呢？", "Our Life", null],
	["ark-kuangmo", "旷漠", "千万年的痕迹，在这里都化为虚无。", "细沙", "细沙"],
	["ark-dicheng", "地城", "地城层叠交错，地城杂乱无章。似乎往哪走都是出路，又似乎往哪走都会晕头转向。向上？还是向下？", "雀跃的炉火", "雀跃的炉火"],
	["ark-qingrang", "青穰", "稻禾青青黍麦黄，锦绣长风抚青穰。", "赴大荒", "赴大荒"],
	["ark-yisu", "意塑", "属于直觉、愿望、本能与臆想的无尽求索。", "Resolutely Burns the Fire of Lives", null],
	["ark-quanwan", "泉湾", "水汽氤氲，在发梢凝成细小的水珠。跟着音乐的节拍甩甩头，给自己下一场欢快的雨。", "Misty Memory", null],
];

const ffmpeg = (args) => execFileSync("ffmpeg", ["-hide_banner", "-loglevel", "error", "-y", ...args], { stdio: ["ignore", "inherit", "inherit"] });
const sha256 = (file) => createHash("sha256").update(fs.readFileSync(file)).digest("hex");
const temp = fs.mkdtempSync(path.join(os.tmpdir(), "chao-scene-pack-"));
fs.mkdirSync(output, { recursive: true });
// The default output sits inside the Godot project: keep the editor from importing it into the installer.
fs.writeFileSync(path.join(output, ".gdignore"), "");

// Converts with ffmpeg into a temporary file, then stores it in the output as <sha256>.<ext>.
function store(ext, args) {
	const scratch = path.join(temp, `scratch.${ext}`);
	ffmpeg([...args, scratch]);
	const id = sha256(scratch);
	const size = fs.statSync(scratch).size;
	fs.copyFileSync(scratch, path.join(output, `${id}.${ext}`));
	fs.rmSync(scratch);
	return { id, size };
}

const scenes = [];
let total = 0;
for (const [id, name, description, song, folder] of SCENES) {
	const picture = path.join(source, `场景_${name}.png`);
	if (!fs.existsSync(picture)) throw new Error(`missing picture: ${picture}`);
	const image = store("webp", ["-i", picture, "-c:v", "libwebp", "-quality", "84", "-compression_level", "6", "-pix_fmt", "yuv420p", "-frames:v", "1"]);
	const thumb = store("webp", ["-i", picture, "-vf", "scale=384:216:flags=lanczos", "-c:v", "libwebp", "-quality", "74", "-pix_fmt", "yuv420p", "-frames:v", "1"]);
	const entry = { id, name, description, image, thumb, bgm: { title: song } };
	if (folder) {
		const mp3 = path.join(source, folder, `${folder}.mp3`);
		const meta = JSON.parse(fs.readFileSync(path.join(source, folder, `${folder}.json`), "utf8"));
		entry.bgm.artists = meta.artists ?? [];
		entry.bgm.album = meta.album ?? "";
		entry.music = store("ogg", ["-i", mp3, "-vn", "-map_metadata", "-1", "-c:a", "libvorbis", "-q:a", "4", "-fflags", "+bitexact"]);
	}
	const bytes = image.size + thumb.size + (entry.music?.size ?? 0);
	total += bytes;
	console.log(`${name.padEnd(4, "　")} ${(bytes / 1048576).toFixed(1).padStart(5)} MB${entry.music ? `  ${song}` : "  （无配乐）"}`);
	scenes.push(entry);
}
fs.rmSync(temp, { recursive: true, force: true });

const catalog = {
	version: 1,
	source: "场景图与音乐来自《明日方舟》（上海鹰角网络科技有限公司），仅用于非盈利同人创作。",
	default: "ark-shiye",
	scenes,
};
fs.mkdirSync(path.dirname(catalogPath), { recursive: true });
fs.writeFileSync(catalogPath, JSON.stringify(catalog, null, "\t") + "\n");
console.log(`\n${scenes.length} scenes, ${(total / 1048576).toFixed(1)} MB in ${output}`);
console.log(`catalog: ${path.relative(repo, catalogPath)}`);
