#!/bin/bash

set -ex

BASE_URL="https://lotabout.me"
MDBOOK_VERSION="v0.4.1"
FIX_CJK_SPACING_VERSION="v0.1.1"

case "$(uname -s)" in
    Linux*)
        # Linux x86_64
        TARGET="x86_64-unknown-linux-gnu"
        ;;
    Darwin*)
        # v0.4.1 / v0.1.1 仅提供 x86_64 macOS 二进制，Apple Silicon 下通过 Rosetta 运行
        TARGET="x86_64-apple-darwin"
        ;;
    *)
        echo "Unsupported OS: $(uname -s)" >&2
        exit 1
        ;;
esac

MDBOOK_URL="https://github.com/rust-lang/mdBook/releases/download/${MDBOOK_VERSION}/mdbook-${MDBOOK_VERSION}-${TARGET}.tar.gz"
FIX_CJK_SPACING_PLUGIN_URL="https://github.com/lotabout/mdbook-fix-cjk-spacing/releases/download/${FIX_CJK_SPACING_VERSION}/mdbook-fix-cjk-spacing-${FIX_CJK_SPACING_VERSION}-${TARGET}.tar.gz"

DIR=$(cd "$(dirname "$0")" && pwd)
TOPDIR=$DIR/..
PUBLIC_DIR=$TOPDIR/public
TARGET_DIR=$PUBLIC_DIR/books

# ensure folder in publish folder
if [ ! -d "$TARGET_DIR" ]; then
    mkdir -p "$TARGET_DIR"
fi

download_and_extract() {
    local url="$1"
    local archive
    archive=$(basename "$url")
    if [ ! -f "$archive" ]; then
        if command -v curl >/dev/null 2>&1; then
            curl -fL "$url" -o "${archive}.tmp"
        else
            wget -O "${archive}.tmp" "$url"
        fi
        mv "${archive}.tmp" "$archive"
    fi
    tar xf "$archive"
}

#==============================================================================
# build books

cd "$DIR"
export PATH="$DIR:$PATH"
download_and_extract "$MDBOOK_URL"
download_and_extract "$FIX_CJK_SPACING_PLUGIN_URL"

cd "$TOPDIR"
for book in $(find books -mindepth 1 -maxdepth 1 -type d); do
    echo "Building $book"
    cd "$TOPDIR/$book"
    mdbook build

    echo "copy to publish folder"
    BOOK_NAME=$(basename "$book")
    if [ -d "$TARGET_DIR/$BOOK_NAME" ]; then
        rm -rf "$TARGET_DIR/$BOOK_NAME"
    fi
    mv book "$TARGET_DIR/$BOOK_NAME"
done

#==============================================================================
# generating sitemap
cd "$PUBLIC_DIR"
BOOK_SITEMAP_NAME=books-sitemap.xml
BOOK_SITEMAP_FILE=$PUBLIC_DIR/$BOOK_SITEMAP_NAME
NOW=$(date +"%Y-%m-%dT%H:%M:%S%z" | sed -E 's/([+-][0-9]{2})([0-9]{2})$/\1:\2/')

# write sitemap header
cat << EOF > "$BOOK_SITEMAP_FILE"
<?xml version="1.0" encoding="UTF-8"?><?xml-stylesheet type="text/xsl" href="sitemap.xsl"?>
<urlset xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xmlns:image="http://www.google.com/schemas/sitemap-image/1.1" xsi:schemaLocation="http://www.sitemaps.org/schemas/sitemap/0.9 http://www.sitemaps.org/schemas/sitemap/0.9/sitemap.xsd" xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">
EOF

# write sitemap entries
for html in $(find books -name "*.html" | grep -v '404\|print'); do
    cat << EOF >> "$BOOK_SITEMAP_FILE"
    <url>
        <loc>$BASE_URL/${html/\.\/}</loc>
        <lastmod>$NOW</lastmod>
        <changefreq>weekly</changefreq>
        <priority>0.6</priority>
    </url>
EOF
done

cat << EOF >> "$BOOK_SITEMAP_FILE"
</urlset>
EOF

#==============================================================================
# add sitemap to global sitemap.xml
SITE_MAP_FILE=$PUBLIC_DIR/sitemap.xml
if [ -f "$SITE_MAP_FILE" ] && ! grep -q "$BASE_URL/$BOOK_SITEMAP_NAME" "$SITE_MAP_FILE"; then
    awk -v loc="$BASE_URL/$BOOK_SITEMAP_NAME" -v lastmod="$NOW" '
        /<\/sitemapindex>/ {
            printf "    <sitemap>\n        <loc>%s</loc>\n        <lastmod>%s</lastmod>\n    </sitemap>\n", loc, lastmod
        }
        { print }
    ' "$SITE_MAP_FILE" > "${SITE_MAP_FILE}.tmp"
    mv "${SITE_MAP_FILE}.tmp" "$SITE_MAP_FILE"
fi
