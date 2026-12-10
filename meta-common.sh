#!/bin/bash
# Shared helpers for append.bash and meta.bash, sourced by both.
#
# An entry looks like:
#
#   password
#   free text
#   ⊥
#   key: value
#   other-key: other value
#   ⊤
#   more free text
#
# Only the lines between the delimiters are metadata. Each "key: value" line
# defines one key: the key is the text before the first ':', the value is the
# rest of the line without leading whitespace. Other lines in the block, such
# as comments or blank lines, are kept as they are.

META_START_DELIMITER="${PASSWORD_STORE_META_START_DELIMITER:-⊥}"
META_END_DELIMITER="${PASSWORD_STORE_META_END_DELIMITER:-⊤}"
# shellcheck disable=SC2034 # used by the scripts that source this file
ATTACHMENTS="${PASSWORD_STORE_ATTACHMENTS_DIR:-$PREFIX/.attachments}"

# meta_parse CONTENT
# Split a decrypted entry into ENTRY_HEAD (lines before the block),
# META_LINES (lines inside it) and ENTRY_TAIL (lines after it). Without a
# complete block, everything goes to ENTRY_HEAD.
meta_parse() {
  ENTRY_HEAD=() META_LINES=() ENTRY_TAIL=()
  local line state="head"
  while IFS= read -r line || [[ -n $line ]]; do
    case $state in
      head)
        if [[ $line == "$META_START_DELIMITER" ]]; then state="meta"; else ENTRY_HEAD+=("$line"); fi ;;
      meta)
        if [[ $line == "$META_END_DELIMITER" ]]; then state="tail"; else META_LINES+=("$line"); fi ;;
      tail)
        ENTRY_TAIL+=("$line") ;;
    esac
  done <<< "$1"

  if [[ $state == meta ]]; then
    # Unterminated block: not metadata, keep the lines where they were.
    ENTRY_HEAD+=("$META_START_DELIMITER" "${META_LINES[@]}")
    META_LINES=()
  fi
}

# meta_get KEY: print the value of KEY; returns 1 if it is not set.
meta_get() {
  local line
  for line in "${META_LINES[@]}"; do
    if _meta_line_key "$line" && [[ $REPLY == "$1" ]]; then
      _meta_line_value "$line"
      printf '%s\n' "$REPLY"
      return 0
    fi
  done
  return 1
}

# meta_set KEY VALUE: replace the first line for KEY, or add one at the end.
meta_set() {
  local i
  for i in "${!META_LINES[@]}"; do
    if _meta_line_key "${META_LINES[i]}" && [[ $REPLY == "$1" ]]; then
      META_LINES[i]="$1: $2"
      return 0
    fi
  done
  META_LINES+=("$1: $2")
}

# meta_render: print the entry with its metadata block.
meta_render() {
  printf '%s\n' "${ENTRY_HEAD[@]}" "$META_START_DELIMITER" "${META_LINES[@]}" "$META_END_DELIMITER" "${ENTRY_TAIL[@]}"
}

# meta_check_key KEY / meta_check_value VALUE: die if the line format
# cannot store it.
meta_check_key() {
  if [[ -z $1 || $1 == *:* || $1 == *$'\n'* || $1 == *$'\r'* || $1 == "#"* || $1 =~ ^[[:space:]] || $1 =~ [[:space:]]$ ]]; then
    die "Error: invalid key '$1'. Keys cannot be empty, start with '#', contain ':' or newlines, or start or end with spaces."
  fi
}

meta_check_value() {
  if [[ $1 == *$'\n'* || $1 == *$'\r'* || $1 =~ ^[[:space:]] ]]; then
    die "Error: values must be a single line and cannot start with spaces."
  fi
}

# --- internals ---------------------------------------------------------------

# Set REPLY to the key of a "key: value" line; returns 1 for other lines.
_meta_line_key() {
  [[ $1 == *:* && $1 != "#"* ]] || return 1
  REPLY=${1%%:*}
  REPLY=${REPLY#"${REPLY%%[![:space:]]*}"}  # trim leading whitespace
  REPLY=${REPLY%"${REPLY##*[![:space:]]}"}  # trim trailing whitespace
  [[ -n $REPLY ]]
}

# Set REPLY to the value of a "key: value" line.
_meta_line_value() {
  REPLY=${1#*:}
  REPLY=${REPLY#"${REPLY%%[![:space:]]*}"}
}

