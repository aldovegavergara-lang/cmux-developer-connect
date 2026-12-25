source_archive() {
    local file=$1 url=$2 digest=$3
    if [[ ! -f "$file" ]]; then
        curl --proto '=https' --proto-redir '=https' --retry 2 -fsSL "$url" -o "$file.tmp"
        mv "$file.tmp" "$file"
    fi
    echo "$digest  $file" | shasum -a 256 -c -
}
