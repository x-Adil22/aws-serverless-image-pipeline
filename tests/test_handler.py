import io
from unittest.mock import Mock

import pytest
from PIL import Image
from src.handler import resize_image, process_record


def sample():
    buf = io.BytesIO()
    Image.new("RGB", (1000, 500), "blue").save(buf, format="PNG")
    return buf.getvalue()


def event():
    return {"s3": {"bucket": {"name": "source"}, "object": {"key": "uploads/a+photo.png", "versionId": "v1"}}}


def test_thumbnail():
    img = Image.open(io.BytesIO(resize_image(sample())))
    assert img.size == (512, 256)
    assert img.format == "JPEG"


def test_invalid_image():
    with pytest.raises(OSError):
        resize_image(b"invalid")


def test_processing():
    s3, table = Mock(), Mock()
    table.get_item.return_value = {}
    s3.get_object.return_value = {"Body": io.BytesIO(sample())}
    result = process_record(event(), s3, table, "output")
    assert result["status"] == "processed"
    s3.get_object.assert_called_once_with(Bucket="source", Key="uploads/a photo.png", VersionId="v1")
    assert s3.put_object.call_args.kwargs["Bucket"] == "output"
    assert table.put_item.call_args.kwargs["Item"]["status"] == "processed"


def test_duplicate():
    s3, table = Mock(), Mock()
    table.get_item.return_value = {"Item": {"event_id": "existing"}}
    assert process_record(event(), s3, table, "output")["status"] == "duplicate"
    s3.get_object.assert_not_called()


def test_skip_non_image():
    s3, table = Mock(), Mock()
    record = event()
    record["s3"]["object"]["key"] = "uploads/file.txt"
    assert process_record(record, s3, table, "output")["status"] == "skipped"
    s3.get_object.assert_not_called()
