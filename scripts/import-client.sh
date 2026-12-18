#!/usr/bin/env bash
# Idempotently imports or updates the Myntra client repository tree into client/
# inside the Mintyx monorepo, promoting client submodules to root .gitmodules
# with matching 160000 gitlink index entries.
#
# Usage: scripts/import-client.sh <source-myntra-repo-or-worktree> [ref]
set -euo pipefail

if [[ $# -lt 1 || $# -gt 2 ]]; then
  echo "Usage: $0 <source-myntra-repo-or-worktree> [ref]" >&2
  exit 2
fi

source_repo="$1"
source_ref="${2:-HEAD}"

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"

if ! git -C "$root" rev-parse --show-toplevel >/dev/null 2>&1; then
  echo "error: $root is not a git repository" >&2
  exit 1
fi

if ! src_commit="$(git -C "$source_repo" rev-parse --verify "${source_ref}^{commit}" 2>/dev/null)"; then
  echo "error: cannot resolve commit '$source_ref' in '$source_repo'" >&2
  exit 1
fi

if ! git -C "$source_repo" cat-file -e "${src_commit}:pubspec.yaml" 2>/dev/null; then
  echo "error: '$source_repo' at '$source_ref' ($src_commit) does not look like the Myntra client root (missing pubspec.yaml)" >&2
  exit 1
fi

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

declare -a sub_paths=()
declare -a sub_urls=()
declare -a sub_branches=()
declare -a sub_shas=()

if git -C "$source_repo" cat-file -e "${src_commit}:.gitmodules" 2>/dev/null; then
  git -C "$source_repo" show "${src_commit}:.gitmodules" >"$work/client.gitmodules"
  while IFS= read -r key; do
    [[ -n "$key" ]] || continue
    section="${key%.path}"
    sub_path="$(git config -f "$work/client.gitmodules" --get "$key")"
    sub_url="$(git config -f "$work/client.gitmodules" --get "${section}.url")"
    sub_branch="$(git config -f "$work/client.gitmodules" --get "${section}.branch" || true)"
    sub_sha="$(git -C "$source_repo" ls-tree "$src_commit" -- "$sub_path" | awk '$2 == "commit" { print $3; exit }')"
    if [[ -z "$sub_sha" ]]; then
      echo "error: submodule '$sub_path' in .gitmodules has no gitlink commit in $src_commit" >&2
      exit 1
    fi
    sub_paths+=("$sub_path")
    sub_urls+=("$sub_url")
    sub_branches+=("$sub_branch")
    sub_shas+=("$sub_sha")
  done < <(git config -f "$work/client.gitmodules" --name-only --get-regexp '^submodule\..*\.path$' || true)
fi

# Preserve any locally checked-out client submodules across re-imports.
mkdir -p "$work/preserved"
for i in "${!sub_paths[@]}"; do
  sp="${sub_paths[$i]}"
  if [[ -e "$root/client/$sp/.git" ]]; then
    mkdir -p "$(dirname "$work/preserved/$sp")"
    mv "$root/client/$sp" "$work/preserved/$sp"
  fi
done

git -C "$root" rm -rf -q --cached --ignore-unmatch client >/dev/null 2>&1 || true
rm -rf "$root/client"
mkdir -p "$root/client"

git -C "$source_repo" archive "$src_commit" | tar -x -C "$root/client"

# Submodules must be declared solely at the monorepo root .gitmodules.
rm -f "$root/client/.gitmodules"

for i in "${!sub_paths[@]}"; do
  sp="${sub_paths[$i]}"
  if [[ -d "$work/preserved/$sp" ]]; then
    rm -rf "$root/client/$sp"
    mkdir -p "$(dirname "$root/client/$sp")"
    mv "$work/preserved/$sp" "$root/client/$sp"
  else
    mkdir -p "$root/client/$sp"
  fi
done

# Scope client/tool/hooks/comment_density.sh and client/tool/strip_check.sh to client/
# when client/ lives inside the monorepo, while preserving identical behavior when
# client/ is mirrored back as the standalone Myntra repository root.
python3 - "$root/client" <<'PY'
import pathlib
import sys

client = pathlib.Path(sys.argv[1])

density = client / "tool" / "hooks" / "comment_density.sh"
if density.is_file():
    text = density.read_text(encoding="utf-8")
    if "client_root=" not in text:
        anchor = 'unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE\n'
        helper = (
            anchor
            + '\nscript_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"\n'
            + 'client_root="$(cd "$script_dir/../.." && pwd -P)"\n'
        )
        if anchor not in text:
            raise SystemExit("unexpected comment_density.sh layout (missing unset header)")
        text = text.replace(anchor, helper, 1)

        old_added = (
            '  repo="$(git -C "$(dirname "$file")" rev-parse --show-toplevel 2>/dev/null || true)"\n'
            '  [ -n "$repo" ] || return 0\n'
        )
        new_added = (
            '  local file_dir\n'
            '  file_dir="$(cd "$(dirname "$file")" 2>/dev/null && pwd -P || true)"\n'
            '  [ -n "$file_dir" ] || return 0\n'
            '  file="$file_dir/$(basename "$file")"\n'
            '  repo="$(git -C "$file_dir" rev-parse --show-toplevel 2>/dev/null || true)"\n'
            '  [ -n "$repo" ] || return 0\n'
            '  repo="$(cd "$repo" && pwd -P)"\n'
            '  case "$client_root" in\n'
            '    "$repo"/*)\n'
            '      case "$file" in\n'
            '        "$client_root"/*) ;;\n'
            '        *) return 0 ;;\n'
            '      esac\n'
            '      ;;\n'
            '  esac\n'
        )
        if old_added not in text:
            raise SystemExit("unexpected comment_density.sh layout (missing added_for repo probe)")
        text = text.replace(old_added, new_added, 1)

        old_changed = (
            'changed_files() {\n'
            '  local repo="$1"\n'
            '  {\n'
            '    git -C "$repo" diff HEAD --name-only -z 2>/dev/null || true\n'
            '    git -C "$repo" ls-files --others --exclude-standard -z 2>/dev/null || true\n'
            '  }\n'
            '}\n'
        )
        new_changed = (
            'changed_files() {\n'
            '  local repo="$1" scope="$2"\n'
            '  {\n'
            '    git -C "$repo" diff HEAD --name-only -z -- "$scope" 2>/dev/null || true\n'
            '    git -C "$repo" ls-files --others --exclude-standard -z -- "$scope" 2>/dev/null || true\n'
            '  }\n'
            '}\n'
        )
        if old_changed not in text:
            raise SystemExit("unexpected comment_density.sh layout (missing changed_files)")
        text = text.replace(old_changed, new_changed, 1)

        old_collect = (
            'collect_changed() {\n'
            '  local repo file\n'
            '  repo="$(git rev-parse --show-toplevel 2>/dev/null || true)"\n'
            '  [ -n "$repo" ] || return 0\n'
            '\n'
            '  while IFS= read -r -d \'\' file; do\n'
            '    evaluate "$repo/$file"\n'
            '  done < <(changed_files "$repo")\n'
            '}\n'
        )
        new_collect = (
            'collect_changed() {\n'
            '  local repo scope file\n'
            '  repo="$(git rev-parse --show-toplevel 2>/dev/null || true)"\n'
            '  [ -n "$repo" ] || return 0\n'
            '  repo="$(cd "$repo" && pwd -P)"\n'
            '  scope="."\n'
            '  case "$client_root" in\n'
            '    "$repo"/*) scope="${client_root#"$repo"/}" ;;\n'
            '  esac\n'
            '\n'
            '  while IFS= read -r -d \'\' file; do\n'
            '    evaluate "$repo/$file"\n'
            '  done < <(changed_files "$repo" "$scope")\n'
            '}\n'
        )
        if old_collect not in text:
            raise SystemExit("unexpected comment_density.sh layout (missing collect_changed)")
        text = text.replace(old_collect, new_collect, 1)
        density.write_text(text, encoding="utf-8")

strip_check = client / "tool" / "strip_check.sh"
if strip_check.is_file():
    stext = strip_check.read_text(encoding="utf-8")
    old_root = "root=$(git rev-parse --show-toplevel)\n"
    new_root = 'root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"\n'
    if old_root in stext:
        strip_check.write_text(stext.replace(old_root, new_root, 1), encoding="utf-8")
PY

# Update root .gitmodules idempotently, preserving any non-client submodules.
touch "$root/.gitmodules"
while IFS= read -r key; do
  [[ -n "$key" ]] || continue
  section="${key%.path}"
  val="$(git config -f "$root/.gitmodules" --get "$key" || true)"
  if [[ "$section" == submodule.client/* || "$val" == client/* ]]; then
    git config -f "$root/.gitmodules" --remove-section "$section" 2>/dev/null || true
  fi
done < <(git config -f "$root/.gitmodules" --name-only --get-regexp '^submodule\..*\.path$' || true)

for i in "${!sub_paths[@]}"; do
  sp="client/${sub_paths[$i]}"
  git config -f "$root/.gitmodules" "submodule.${sp}.path" "$sp"
  git config -f "$root/.gitmodules" "submodule.${sp}.url" "${sub_urls[$i]}"
  if [[ -n "${sub_branches[$i]}" ]]; then
    git config -f "$root/.gitmodules" "submodule.${sp}.branch" "${sub_branches[$i]}"
  fi
done

if [[ ! -s "$root/.gitmodules" ]]; then
  rm -f "$root/.gitmodules"
else
  git -C "$root" add .gitmodules
fi

# Register submodule gitlinks BEFORE staging client/ so git add never descends into
# any locally populated submodule checkout.
for i in "${!sub_paths[@]}"; do
  sp="client/${sub_paths[$i]}"
  git -C "$root" update-index --add --cacheinfo "160000,${sub_shas[$i]},${sp}"
done

git -C "$root" add -A client

# Re-assert gitlink SHAs in case an empty directory or index refresh touched them.
for i in "${!sub_paths[@]}"; do
  sp="client/${sub_paths[$i]}"
  git -C "$root" update-index --add --cacheinfo "160000,${sub_shas[$i]},${sp}"
done

echo "==> imported Myntra client ($src_commit) into client/"
for i in "${!sub_paths[@]}"; do
  echo "  submodule client/${sub_paths[$i]} @ ${sub_shas[$i]}"
done
