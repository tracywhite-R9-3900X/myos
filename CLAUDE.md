# Nocturne (placeholder name)

**The OS has no real name yet.** "Nocturne" is a stand-in the owner asked for. It lives in the file `NAME`
(and the README title); that is what people see. Commands, folders and the repository stay `myos` until
the real name is chosen, so they are renamed only once. Check a real name properly before using it.

An atomic desktop OS on Fedora bootc. The owner does not code: read the `os-explain` skill before
reporting. Use `os-build` before changing anything here, and `os-security` for packages, CI, keys and
sandboxing.

- Check scripts with `shellcheck -S warning build/*.sh tests/*.sh signing/*.sh nvidia/*.sh live/*.sh system_files/usr/bin/* system_files/usr/libexec/myos/* system_files/usr/share/myos/arch/start system_files/usr/share/myos/arch/open-link system_files/usr/share/myos/arch/bwrap system_files/usr/lib/greenboot/check/required.d/* system_files/usr/lib/greenboot/green.d/* nvidia/files/usr/libexec/myos/*`.
- The full build and VM test run only in GitHub Actions. "It passes shellcheck" is not "it works".
- New package: add it to `packages/fedora.txt` with a reason.
- Never weaken or skip a check in `tests/boot-test.sh` to make a build pass.
- `:latest` build tools and the base image are not pinned by digest yet. Pin them from the first
  successful run's `digests.txt`.
