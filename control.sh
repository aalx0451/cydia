#!/usr/bin/env bash
src=$1
dir=${2:-_}
sed -e "s@^\(Version:\).*@\1 $(./version.sh)@" "${src}"
echo "Installed-Size: $(du -sk "${dir}" | cut -f 1)"
