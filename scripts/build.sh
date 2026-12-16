#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
rm -rf build/package build/function.zip
mkdir -p build/package
python -m pip install --platform manylinux2014_x86_64 --implementation cp --python-version 3.12 --only-binary=:all: --target build/package 'Pillow>=11.3,<13' 'boto3>=1.35,<2'
cp src/handler.py build/package/
(cd build/package && python -m zipfile -c ../function.zip ./*)
