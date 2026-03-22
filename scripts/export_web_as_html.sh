#!/bin/zsh

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
STAMP="${1:-$(date +%Y%m%d-%H%M%S)}"
EXPORT_ROOT="$ROOT_DIR/html_export"
EXPORT_DIR="$EXPORT_ROOT/attendance_app_web_html_$STAMP"
ZIP_FILE="$EXPORT_ROOT/attendance_app_web_html_$STAMP.zip"

echo "Building Flutter web bundle..."
cd "$ROOT_DIR"
flutter build web

echo "Preparing HTML export folder..."
mkdir -p "$EXPORT_ROOT"
ditto "$ROOT_DIR/build/web" "$EXPORT_DIR"

echo "Creating zip package..."
cd "$EXPORT_ROOT"
zip -qr "$ZIP_FILE" "attendance_app_web_html_$STAMP"

echo
echo "HTML export ready:"
echo "Folder: $EXPORT_DIR"
echo "Zip:    $ZIP_FILE"
echo
echo "Note: Flutter web output already ships as hostable HTML package"
echo "with index.html plus JS/CSS/assets."
