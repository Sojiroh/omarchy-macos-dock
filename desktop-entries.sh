#!/bin/bash

# Reads what the shell needs from desktop entries beyond what Quickshell
# parses, one line per finding:
#   hidden<TAB><id>
#     the entry stays out of the launcher
#   dock-click<TAB><mode><TAB><id>
#     its X-Omarchy-Dock-Click: how a dock click on the running app answers,
#     with a new window (new) or one on this workspace if any (workspace)

desktop_names=${1:-}

# The directories searched are named by the environment and hold whatever is
# installed, so the scan is bounded however much that is: this many entries,
# none larger than this or with a longer id, and all of it within this many
# seconds. Past a limit the shell goes without the rest. What is reported is
# bounded with it: an id, and one of the two click modes or none.
max_entries=2048
max_entry_kb=256
max_id_length=255
deadline=10

declare -A seen_ids=()
files=()
ids=()

collect_dir() {
  local dir=$1
  local file id
  local left=$(( deadline - SECONDS ))
  local room=$(( max_entries - ${#files[@]} ))

  [[ -d $dir ]] || return 0
  (( left > 0 && room > 0 )) || return 0

  while IFS= read -r -d '' file; do
    id=${file#"$dir"/}
    id=${id%.desktop}
    id=${id//\//-}
    (( ${#id} <= max_id_length )) || continue
    [[ -n ${seen_ids[$id]+set} ]] && continue
    seen_ids[$id]=1
    files+=("$file")
    ids+=("$id")
  done < <(timeout "$left" find "$dir" -type f -name '*.desktop' -size "-$(( max_entry_kb + 1 ))k" -print0 2>/dev/null | head -z -n "$room" | sort -z)
}

collect_dir "$HOME/.local/share/applications"

IFS=":" read -ra data_dirs <<< "${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
for data_dir in "${data_dirs[@]}"; do
  [[ -n $data_dir ]] && collect_dir "$data_dir/applications"
done

collect_dir "$HOME/.nix-profile/share/applications"

(( ${#files[@]} > 0 )) || exit 0

# Reading them gets what is left of the time. A scan cut short has findings for
# only some of the entries, and says so with its exit status.
left=$(( deadline - SECONDS ))
(( left > 0 )) || exit 124

timeout "$left" awk -v desktop_names="$desktop_names" '
  BEGIN {
    n = split(desktop_names, parts, ":")
    for (i = 1; i <= n; i++) {
      if (parts[i] != "") desktops[parts[i]] = 1
    }
  }

  function desktop_matches(list,    m, entries, i) {
    m = split(list, entries, ";")
    for (i = 1; i <= m; i++) {
      if (entries[i] != "" && (entries[i] in desktops)) return 1
    }
    return 0
  }

  BEGINFILE {
    if ((getline id < "/dev/fd/3") <= 0) id = ""
    in_desktop_entry = 0
    hidden = 0
    only_show_in = ""
    not_show_in = ""
    dock_click = ""
    if (ERRNO != "") nextfile
  }

  {
    sub(/\r$/, "")
    if ($0 ~ /^\[.*\]$/) {
      in_desktop_entry = ($0 == "[Desktop Entry]")
      next
    }
    if (!in_desktop_entry) next
    eq = index($0, "=")
    if (eq == 0) next

    key = substr($0, 1, eq - 1)
    value = substr($0, eq + 1)

    if ((key == "Hidden" || key == "NoDisplay") && value == "true") {
      hidden = 1
    } else if (key == "OnlyShowIn") {
      only_show_in = value
    } else if (key == "NotShowIn") {
      not_show_in = value
    } else if (key == "X-Omarchy-Dock-Click" && (value == "new" || value == "workspace")) {
      dock_click = value
    }
  }

  ENDFILE {
    if (id != "") {
      if (only_show_in != "" && !desktop_matches(only_show_in)) hidden = 1
      if (not_show_in != "" && desktop_matches(not_show_in)) hidden = 1
      if (hidden) printf "hidden\t%s\n", id
      if (dock_click != "") printf "dock-click\t%s\t%s\n", dock_click, id
    }
  }
' "${files[@]}" 3< <(printf '%s\n' "${ids[@]}")
