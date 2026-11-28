// Builds the built-in sound presets in assets/audio/presets from CC0 sources (see assets/audio/CREDITS.txt).
// node tools/audio/build_presets.mjs <root>   — <root> holds the downloaded packs:
//   x/25-CC0-bang-sfx, x/sci-fi_sounds/Audio, x/sci-fi-sfx, x/Digital_SFX_Set, x/100-CC0-SFX_0, dl/files
// Needs ffmpeg on PATH. Each preset is trimmed, faded, loudness-normalised and written as Ogg Vorbis.
import {execFileSync} from 'node:child_process';
import {mkdirSync} from 'node:fs';
import {join} from 'node:path';
import {fileURLToPath} from 'node:url';

export const PRESETS = [
  // id, Chinese name, source, start, length (0 = whole)
  ['rifle', '步枪', 'x/25-CC0-bang-sfx/shot_01.ogg', 0, 0],
  ['pistol', '手枪', 'x/25-CC0-bang-sfx/shot_02.ogg', 0, 0],
  ['machine_gun', '机枪', 'x/25-CC0-bang-sfx/shot_03.ogg', 0, 0, {repeat: 5, gap: 0.075}],
  ['musket', '火药枪', 'dl/files/Black_Powder.wav', 0, 1.6],
  ['cannon', '坦克炮', 'x/25-CC0-bang-sfx/cannon_01.ogg', 0, 0],
  ['artillery', '火炮', 'x/25-CC0-bang-sfx/cannon_02.ogg', 0, 0],
  ['heavy_gun', '重炮', 'dl/files/cannon_fire.ogg', 0, 2.2],
  ['rocket', '火箭', 'dl/files/l.mp3', 0, 2.2],
  ['laser', '激光', 'x/sci-fi_sounds/Audio/laserLarge_000.ogg', 0, 0],
  ['explosion_small', '小爆炸', 'x/sci-fi_sounds/Audio/explosionCrunch_000.ogg', 0, 0],
  ['explosion', '爆炸', 'x/sci-fi_sounds/Audio/explosionCrunch_001.ogg', 0, 0],
  ['explosion_large', '大爆炸', 'x/sci-fi_sounds/Audio/lowFrequency_explosion_000.ogg', 0, 0],
  ['explosion_heavy', '巨型爆炸', 'dl/files/Chunky_Explosion.mp3', 0, 2.6],
  ['bomb', '炸弹', 'dl/files/mechanical_explosion.wav', 0, 0],
  ['shell_impact', '炮弹命中', 'dl/files/cannon_hit.ogg', 0, 2.0],
  ['metal_hit', '金属撞击', 'x/sci-fi_sounds/Audio/impactMetal_000.ogg', 0, 0],
  ['slam', '重击', 'x/100-CC0-SFX_0/slam_02.ogg', 0, 0],
  ['machine', '机械', 'x/100-CC0-SFX_0/machine_01.ogg', 0, 0],
  ['shield', '护盾', 'x/sci-fi_sounds/Audio/forceField_000.ogg', 0, 0],
  ['power_up', '增益', 'x/Digital_SFX_Set/powerUp1.mp3', 0, 0],
  ['power_down', '减益', 'x/Digital_SFX_Set/phaserDown3.mp3', 0, 0],
  ['zap', '电击', 'x/Digital_SFX_Set/zap1.mp3', 0, 0],
  ['teleport', '传送', 'x/sci-fi-sfx/teleport_02.ogg', 0, 0],
  ['summon', '召唤', 'x/sci-fi-sfx/teleport_01.ogg', 0, 0],
  ['gong', '铜锣', 'x/100-CC0-SFX_0/gong_01.ogg', 0, 0],
  ['firework', '礼花', 'x/25-CC0-bang-sfx/fw_02.ogg', 0, 0],
];

const root = process.argv[2];
if (root) {
  const out = new URL('../../assets/audio/presets/', import.meta.url);
  mkdirSync(out, {recursive: true});
  for (const [id, , source, start, length, extra = {}] of PRESETS) {
    const input = join(root, source);
    const target = fileURLToPath(new URL(id + '.ogg', out));
    const args = ['-v', 'error', '-y'];
    let filter;
    if (extra.repeat) {
      for (let i = 0; i < extra.repeat; i++) args.push('-i', input);
      const delays = Array.from({length: extra.repeat}, (_, i) => `[${i}:a]adelay=${Math.round(i * extra.gap * 1000)}|${Math.round(i * extra.gap * 1000)}[d${i}]`);
      filter = delays.join(';') + ';' + Array.from({length: extra.repeat}, (_, i) => `[d${i}]`).join('') + `amix=inputs=${extra.repeat}:normalize=0,`;
    } else {
      if (start) args.push('-ss', String(start));
      if (length) args.push('-t', String(length));
      args.push('-i', input);
      filter = '[0:a]';
    }
    const fadeOut = length ? `afade=t=out:st=${Math.max(0, length - 0.35)}:d=0.35,` : '';
    filter += `${fadeOut}loudnorm=I=-17:TP=-1.5:LRA=11,aresample=44100,apad=pad_dur=0.02[out]`;
    if (!extra.repeat) filter = filter.replace(/^\[0:a\]/, '[0:a]');
    args.push('-filter_complex', filter, '-map', '[out]', '-ac', '2', '-c:a', 'libvorbis', '-q:a', '5', target);
    execFileSync('ffmpeg', args, {stdio: 'inherit'});
    console.log(id);
  }
}
