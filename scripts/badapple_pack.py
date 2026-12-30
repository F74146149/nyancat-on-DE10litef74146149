#!/usr/bin/env python3
"""Bad Apple 1-bpp 轉檔工具（給 SLM32 的 SDRAM + rt.fb_mono 使用）。

輸出二進位格式（小端序 32-bit word，對齊 sdram_bridge 與 rt.fb_mono）：
  - Offset 0x0000_0000 (4 bytes): uint32_le frame_count（總影格數，< 65536）
  - Offset 0x0000_0004 起：連續 frame_count 張影格，每張 2,400 bytes：
      - 120 行 × 每行 5 個 32-bit word（160 像素，1 bit/像素）
      - 每個 32-bit word 內，最左邊的像素在 bit 31（MSB），最右邊在 bit 0（LSB）
      - 1 = 白色（fg = 15），0 = 黑色（bg = 0）

用法範例：
  1. 從影片轉檔（需要系統有 ffmpeg 與 Pillow）：
       python3 scripts/badapple_pack.py badapple.mp4 -o build/badapple.bin --fps 10
  2. 從圖片資料夾轉檔（檔名排序）：
       python3 scripts/badapple_pack.py frames_dir/ -o build/badapple.bin
  3. 產生合成測試動畫（不用先抓影片就能驗證流程，例如 30 張）：
       python3 scripts/badapple_pack.py --demo 30 -o build/badapple_demo.bin
"""

import argparse
import glob
import os
import shutil
import struct
import subprocess
import sys
import tempfile

WIDTH = 160
HEIGHT = 120
ROW_WORDS = WIDTH // 32  # 5 words per row
FRAME_WORDS = HEIGHT * ROW_WORDS  # 600 words
FRAME_BYTES = FRAME_WORDS * 4  # 2,400 bytes
SDRAM_MAX_BYTES = 64 * 1024 * 1024  # 64 MB


def pack_gray_pixels(pixels, threshold):
    """把長度 160*120 的灰階像素 (0..255) 打包成 600 個 32-bit little-endian word。"""
    out = bytearray(FRAME_BYTES)
    idx = 0
    for y in range(HEIGHT):
        row_off = y * WIDTH
        for w in range(ROW_WORDS):
            word = 0
            base = row_off + w * 32
            for b in range(32):
                if pixels[base + b] >= threshold:
                    word |= 1 << (31 - b)
            struct.pack_into("<I", out, idx, word)
            idx += 4
    return bytes(out)


def pack_image_file(path, threshold):
    from PIL import Image

    with Image.open(path) as img:
        gray = img.convert("L").resize((WIDTH, HEIGHT), Image.BILINEAR)
        pixels = list(gray.getdata())
    return pack_gray_pixels(pixels, threshold)


def generate_demo_frame(frame_idx, total_frames):
    """產生簡單的 160x120 黑白移動方塊與掃描線測試動畫（不依賴 Pillow）。"""
    pixels = [0] * (WIDTH * HEIGHT)
    box_w, box_h = 32, 24
    # 左右來回移動的白色方塊
    span_x = WIDTH - box_w
    t = frame_idx % (2 * max(1, total_frames // 2))
    bx = (frame_idx * 7) % (span_x + 1)
    by = (frame_idx * 5) % (HEIGHT - box_h + 1)

    for y in range(HEIGHT):
        for x in range(WIDTH):
            # 外框白線 + 移動白色方塊
            if y == 0 or y == HEIGHT - 1 or x == 0 or x == WIDTH - 1:
                pixels[y * WIDTH + x] = 255
            elif bx <= x < bx + box_w and by <= y < by + box_h:
                pixels[y * WIDTH + x] = 255
    return pack_gray_pixels(pixels, 128)


def extract_video_frames(video_path, fps, tmp_dir):
    if shutil.which("ffmpeg") is None:
        sys.exit("錯誤：找不到 ffmpeg，請先安裝 ffmpeg 或改用已拆好的圖片資料夾。")
    pattern = os.path.join(tmp_dir, "frame_%06d.png")
    cmd = [
        "ffmpeg",
        "-hide_banner",
        "-loglevel",
        "error",
        "-i",
        video_path,
        "-vf",
        f"fps={fps},scale={WIDTH}:{HEIGHT}",
        pattern,
    ]
    subprocess.run(cmd, check=True)
    return sorted(glob.glob(os.path.join(tmp_dir, "frame_*.png")))


def collect_image_files(input_dir):
    exts = (".png", ".jpg", ".jpeg", ".bmp", ".pgm", ".ppm")
    files = [
        os.path.join(input_dir, f)
        for f in sorted(os.listdir(input_dir))
        if f.lower().endswith(exts)
    ]
    if not files:
        sys.exit(f"錯誤：資料夾 {input_dir} 裡沒有支援的圖片檔。")
    return files


def main():
    parser = argparse.ArgumentParser(description="Bad Apple 1-bpp 轉檔工具（SLM32 SDRAM）")
    parser.add_argument("input", nargs="?", help="影片檔（.mp4 等）或圖片資料夾")
    parser.add_argument("-o", "--output", required=True, help="輸出的 .bin 路徑")
    parser.add_argument("--fps", type=float, default=10.0, help="影片抽幀 FPS（預設 10）")
    parser.add_argument("--threshold", type=int, default=128, help="黑白二值化門檻 0-255（預設 128）")
    parser.add_argument("--max-frames", type=int, default=0, help="最多轉換張數（0 表示不限）")
    parser.add_argument("--demo", type=int, default=0, help="產生 N 張合成測試動畫（不需影片檔）")
    args = parser.parse_args()

    frames_data = []
    if args.demo > 0:
        for i in range(args.demo):
            frames_data.append(generate_demo_frame(i, args.demo))
    else:
        if not args.input:
            parser.error("請指定輸入影片或圖片資料夾，或使用 --demo N。")
        if os.path.isdir(args.input):
            paths = collect_image_files(args.input)
            if args.max_frames > 0:
                paths = paths[: args.max_frames]
            for p in paths:
                frames_data.append(pack_image_file(p, args.threshold))
        elif os.path.isfile(args.input):
            with tempfile.TemporaryDirectory() as tmp_dir:
                paths = extract_video_frames(args.input, args.fps, tmp_dir)
                if args.max_frames > 0:
                    paths = paths[: args.max_frames]
                for p in paths:
                    frames_data.append(pack_image_file(p, args.threshold))
        else:
            sys.exit(f"錯誤：找不到輸入路徑 {args.input}")

    frame_count = len(frames_data)
    if frame_count == 0:
        sys.exit("錯誤：沒有產生任何影格。")
    if frame_count >= 65536:
        sys.exit(f"錯誤：影格數 {frame_count} 超過 65535（播放程式 header 讀低 16 bit）。")

    total_bytes = 4 + frame_count * FRAME_BYTES
    if total_bytes > SDRAM_MAX_BYTES:
        sys.exit(f"錯誤：輸出大小 {total_bytes} bytes 超過 SDRAM 容量 64 MB。")

    out_dir = os.path.dirname(args.output)
    if out_dir:
        os.makedirs(out_dir, exist_ok=True)

    with open(args.output, "wb") as f:
        f.write(struct.pack("<I", frame_count))
        for frame in frames_data:
            f.write(frame)

    print(
        f"完成：{args.output} | {frame_count} 張影格 | "
        f"{total_bytes:,} bytes ({total_bytes / (1024 * 1024):.2f} MB / 64 MB)"
    )


if __name__ == "__main__":
    main()
