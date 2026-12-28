#!/usr/bin/env python3
"""Audit vehicle texture sources and build a contact sheet for visual QA."""
import base64
import hashlib
import json
import mimetypes
import shutil
import struct
from pathlib import Path

from PIL import Image, ImageDraw, ImageOps

ROOT = Path(__file__).resolve().parents[1]
VEHICLES = ROOT / "godot" / "assets" / "vehicles"
OUT = ROOT / "build" / "vehicle-texture-audit"
RAW = OUT / "source-textures"
EXTRACTED = OUT / "extracted-glb"


def extract_glb_images(glb_path: Path, destination: Path) -> list[Path]:
    data = glb_path.read_bytes()
    if len(data) < 20 or data[:4] != b"glTF":
        raise ValueError(f"Not a valid GLB: {glb_path}")
    _, version, total_length = struct.unpack_from("<4sII", data, 0)
    if version != 2 or total_length > len(data):
        raise ValueError(f"Unsupported or truncated GLB: {glb_path}")

    offset = 12
    document = None
    binary = b""
    while offset + 8 <= total_length:
        chunk_length, chunk_type = struct.unpack_from("<II", data, offset)
        offset += 8
        chunk = data[offset:offset + chunk_length]
        offset += chunk_length
        if chunk_type == 0x4E4F534A:
            document = json.loads(chunk.decode("utf-8").rstrip(" \t\r\n\0"))
        elif chunk_type == 0x004E4942:
            binary = chunk
    if document is None:
        raise ValueError(f"GLB has no JSON chunk: {glb_path}")

    destination.mkdir(parents=True, exist_ok=True)
    outputs = []
    for index, image_def in enumerate(document.get("images", [])):
        image_bytes = None
        mime = image_def.get("mimeType", "image/png")
        uri = image_def.get("uri")
        if uri and uri.startswith("data:"):
            header, encoded = uri.split(",", 1)
            if ";base64" in header:
                image_bytes = base64.b64decode(encoded)
                mime = header[5:].split(";")[0] or mime
        elif "bufferView" in image_def:
            view = document.get("bufferViews", [])[image_def["bufferView"]]
            start = int(view.get("byteOffset", 0))
            end = start + int(view["byteLength"])
            image_bytes = binary[start:end]
        if not image_bytes:
            continue
        suffix = mimetypes.guess_extension(mime) or ".img"
        if suffix == ".jpe":
            suffix = ".jpg"
        output = destination / f"image_{index:02d}{suffix}"
        output.write_bytes(image_bytes)
        outputs.append(output)
    return outputs


def inspect_image(path: Path, vehicle: str, source_kind: str) -> dict:
    info = {
        "vehicle": vehicle,
        "source": source_kind,
        "file": str(path.relative_to(OUT)),
        "bytes": path.stat().st_size,
        "sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
        "decode_ok": False,
    }
    try:
        with Image.open(path) as image:
            info.update(
                decode_ok=True,
                format=image.format,
                width=image.width,
                height=image.height,
                mode=image.mode,
            )
            image.verify()
    except Exception as exc:
        info["decode_error"] = str(exc)
    return info


def add_images(vehicle: str, source_kind: str, paths: list[Path], records: list, previews: list) -> None:
    for source in paths:
        copied = RAW / vehicle / source.name
        copied.parent.mkdir(parents=True, exist_ok=True)
        if source.resolve() != copied.resolve():
            shutil.copy2(source, copied)
        record = inspect_image(copied, vehicle, source_kind)
        records.append(record)
        if record["decode_ok"]:
            with Image.open(copied) as image:
                previews.append((vehicle, copied.name, image.convert("RGB").copy(), record))


def make_contact_sheet(items: list, target: Path) -> None:
    if not items:
        return
    tile_w, tile_h, label_h, columns = 320, 220, 48, 3
    rows = (len(items) + columns - 1) // columns
    sheet = Image.new("RGB", (columns * tile_w, rows * (tile_h + label_h)), "#171b22")
    draw = ImageDraw.Draw(sheet)
    for index, (vehicle, name, image, record) in enumerate(items):
        x = (index % columns) * tile_w
        y = (index // columns) * (tile_h + label_h)
        thumb = ImageOps.contain(image, (tile_w - 16, tile_h - 16))
        sheet.paste(thumb, (x + (tile_w - thumb.width) // 2, y + (tile_h - thumb.height) // 2))
        dims = f"{record.get('width', '?')}x{record.get('height', '?')}"
        draw.text((x + 8, y + tile_h + 4), f"{vehicle} / {name}"[:46], fill="#ffffff")
        draw.text((x + 8, y + tile_h + 24), dims, fill="#b8c4d6")
    target.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(target, format="PNG", optimize=True)


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    records, previews = [], []
    supported = {".png", ".jpg", ".jpeg", ".tga", ".webp", ".bmp"}
    for vehicle in ("bugatti", "ford"):
        folder = VEHICLES / vehicle
        images = sorted(p for p in folder.rglob("*") if p.is_file() and p.suffix.lower() in supported)
        add_images(vehicle, "external archive texture", images, records, previews)

    mercedes = VEHICLES / "mercedes_benz_amg_gt3_red_bull.glb"
    if mercedes.is_file():
        try:
            embedded = extract_glb_images(mercedes, EXTRACTED / "mercedes")
            add_images("mercedes", "embedded GLB texture", embedded, records, previews)
        except Exception as exc:
            records.append({"vehicle": "mercedes", "source": "embedded GLB", "decode_ok": False, "decode_error": str(exc)})

    make_contact_sheet(previews, OUT / "vehicle-texture-contact-sheet.png")
    summary = {
        "image_count": len(records),
        "decoded_count": sum(1 for item in records if item.get("decode_ok")),
        "failed_count": sum(1 for item in records if not item.get("decode_ok")),
        "images": records,
    }
    (OUT / "vehicle-texture-audit.json").write_text(json.dumps(summary, indent=2), encoding="utf-8")
    lines = [
        "# Vehicle source texture audit",
        "",
        f"- Files inspected: {summary['image_count']}",
        f"- Decoded successfully: {summary['decoded_count']}",
        f"- Failed to decode: {summary['failed_count']}",
        "",
        "| Vehicle | Source file | Dimensions | Format | Decode |",
        "|---|---|---:|---|---|",
    ]
    for item in records:
        dims = f"{item.get('width', '?')}x{item.get('height', '?')}"
        lines.append(
            f"| {item['vehicle']} | {Path(item.get('file', '?')).name} | {dims} | "
            f"{item.get('format', '?')} | {'OK' if item.get('decode_ok') else 'FAILED'} |"
        )
    (OUT / "README.md").write_text("\n".join(lines) + "\n", encoding="utf-8")
    print("\n".join(lines))


if __name__ == "__main__":
    main()
