#!/usr/bin/env bash

if [[ -n ${CYDIA_VERSION:-} ]]; then
    version="${CYDIA_VERSION}"
elif git describe --tags --match="v*" --dirty="+" >/dev/null 2>&1; then
    version=$(git describe --tags --match="v*" --dirty="+" | sed -e 's@-\([^-]*\)-\([^-]*\)$@+\1.\2@;s@^v@@;s@%@~@g')
else
    rev_count=$(git rev-list --count HEAD 2>/dev/null || echo 0)
    rev_hash=$(git rev-parse --short HEAD 2>/dev/null || echo unknown)
    version="2.0+${rev_count}.g${rev_hash}"
fi

if grep -q '#define ForRelease 0' MobileCydia.mm 2>/dev/null; then
    version="${version}~srk"
fi

define="#define CYDIA_VERSION \"${version}\""
before=$(cat Version.h 2>/dev/null || true)

if [[ ${before} != ${define} ]]; then
    echo "${define}" >Version.h
fi

echo "${version}"
