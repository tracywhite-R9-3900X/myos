#!/usr/bin/env bash
# Installs everything listed in packages/fedora.txt from Fedora's own repos.
set -euo pipefail

mapfile -t wanted < <(sed -e 's/#.*//' -e 's/[[:space:]]*$//' -e '/^$/d' /ctx/packages/fedora.txt)

# Report every wrong name at once instead of failing on the first.
missing=()
for pkg in "${wanted[@]}"; do
    # First by name (also matches "name.i686"), then by file path or other provided name.
    if [[ -z "$(dnf5 -q repoquery "$pkg" 2>/dev/null)" &&
        -z "$(dnf5 -q repoquery --whatprovides "$pkg" 2>/dev/null)" ]]; then
        missing+=("$pkg")
    fi
done
if ((${#missing[@]})); then
    printf 'Not found in Fedora: %s\n' "${missing[@]}" >&2
    exit 1
fi

# No "weak" dependencies: only what we listed and what it cannot run without.
dnf5 -y install --setopt=install_weak_deps=False "${wanted[@]}"

# Some drivers are in an extra package that nothing asks for, the one for Xbox controllers too. It must fit the kernel exactly.
dnf5 -y install --setopt=install_weak_deps=False "kernel-modules-extra-$(ls /usr/lib/modules)"

# Did everything arrive, and not only its 32-bit version? The first 20 builds had no 64-bit Vulkan driver that way.
for pkg in "${wanted[@]}"; do
    case $pkg in
        *.i686) kinds=i686 pkg=${pkg%.i686} ;;
        *.x86_64) kinds=x86_64 pkg=${pkg%.x86_64} ;;
        *) kinds='x86_64|noarch' ;;
    esac
    arrived=$(rpm -q --whatprovides --qf '%{ARCH}\n' "$pkg" || true)
    grep -qxE "$kinds" <<<"$arrived" || missing+=("$pkg ($kinds)")
done
if ((${#missing[@]})); then
    printf 'Did not arrive: %s\n' "${missing[@]}" >&2
    exit 1
fi
