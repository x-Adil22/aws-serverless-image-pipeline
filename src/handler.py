"""S3 event handler: create thumbnails, preserve originals and record metadata."""
import hashlib
import io
import os
from urllib.parse import unquote_plus

import boto3
from PIL import Image, ImageOps

MAX_BYTES = 10 * 1024 * 1024
Image.MAX_IMAGE_PIXELS = 20_000_000


def resize_image(data: bytes, size: int = 512) -> bytes:
    """Return an RGB JPEG thumbnail without enlarging the source."""
    if len(data) > MAX_BYTES:
        raise ValueError("Image exceeds 10 MiB")
    with Image.open(io.BytesIO(data)) as image:
        if image.format not in {"JPEG", "PNG", "WEBP"}:
            raise ValueError("Unsupported image type")
        if image.width * image.height > Image.MAX_IMAGE_PIXELS:
            raise ValueError("Image exceeds pixel limit")
        image = ImageOps.exif_transpose(image).convert("RGBA")
        image.thumbnail((size, size))
        canvas = Image.new("RGB", image.size, "white")
        canvas.paste(image, mask=image.getchannel("A"))
        result = io.BytesIO()
        canvas.save(result, format="JPEG", quality=85, optimize=True)
        return result.getvalue()


def process_record(record, s3, table, output_bucket):
    bucket = record["s3"]["bucket"]["name"]
    obj = record["s3"]["object"]
    key = unquote_plus(obj["key"])
    if not key.lower().endswith((".jpg", ".jpeg", ".png", ".webp")):
        return {"status": "skipped", "key": key}
    version = obj.get("versionId")
    identity = version or obj.get("sequencer") or obj.get("eTag")
    if not identity:
        raise ValueError("Missing S3 object identity")
    event_id = hashlib.sha256(f"{bucket}\0{key}\0{identity}".encode()).hexdigest()
    if table.get_item(Key={"event_id": event_id}, ConsistentRead=True).get("Item"):
        return {"status": "duplicate", "event_id": event_id}
    args = {"Bucket": bucket, "Key": key}
    if version:
        args["VersionId"] = version
    response = s3.get_object(**args)
    stream = response["Body"]
    try:
        if response.get("ContentLength", 0) > MAX_BYTES:
            raise ValueError("Image exceeds 10 MiB")
        data = stream.read(MAX_BYTES + 1)
    finally:
        stream.close()
    thumbnail = resize_image(data)
    target = f"thumbnails/{event_id}.jpg"
    s3.put_object(Bucket=output_bucket, Key=target, Body=thumbnail, ContentType="image/jpeg")
    table.put_item(Item={"event_id": event_id, "source_bucket": bucket, "source_key": key,
                         "source_version": str(identity), "output_key": target,
                         "input_bytes": len(data), "output_bytes": len(thumbnail),
                         "status": "processed"})
    return {"status": "processed", "event_id": event_id, "output_key": target}


def lambda_handler(event, context):
    s3 = boto3.client("s3")
    table = boto3.resource("dynamodb").Table(os.environ["METADATA_TABLE"])
    results = [process_record(r, s3, table, os.environ["OUTPUT_BUCKET"]) for r in event.get("Records", [])]
    print({"results": results})
    return {"results": results}
