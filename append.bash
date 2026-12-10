#!/bin/bash

# shellcheck source=meta-common.sh
source "$(dirname "${BASH_SOURCE[0]}")/meta-common.sh"

cmd_append_usage() {
  cat <<- EOF
Usage:
    $PROGRAM append pass-name key-name [value|file-path]
        Add or update a "key: value" line in the entry's metadata.
EOF
  exit 0
}

cmd_append() {
  local path="$1"
  local key="$2"
  local value="$3"
  local passfile="$PREFIX/$path.gpg"
  check_sneaky_paths "$path"
  set_git "$passfile"

  # Validate input parameters
  if [[ -z $key || -z $path ]]; then
    cmd_append_usage
  elif [[ ! -f $passfile ]]; then
    die "Error: $path is not in the password store."
  fi
  meta_check_key "$key"
  if [[ -z $value ]]; then
    # Prompt user for value if not provided
    read -r -p "Write the value for $key: " value || exit 1
  fi
  meta_check_value "$value"

  set_gpg_recipients "$(dirname "$path")"

  # Decrypt and split the entry into text and metadata
  local content
  content="$($GPG -d "${GPG_OPTS[@]}" "$passfile")" || die "Decryption failed"
  meta_parse "$content"

  # Confirm before replacing an existing key
  local previous_value
  if previous_value=$(meta_get "$key"); then
    read -r -p "This key exists in the document, would you replace it? [y/N] " response
    [[ $response == [yY] ]] || exit 1
  fi

  # Handle attachment if the value is a file
  local file_name=""
  if [[ -f $value ]]; then
    read -r -p "You want to attach the file? [y/N] " response
    if [[ $response == [yY] ]]; then
      # Generate a random file name for the encrypted attachment
      file_name=$(tr -dc 'a-zA-Z0-9' < /dev/urandom | head -c 16)
      mkdir -p "$ATTACHMENTS"
      # Attempt to encrypt the file until successful
      while ! $GPG -e "${GPG_RECIPIENT_ARGS[@]}" -o "$ATTACHMENTS/$file_name.gpg" "${GPG_OPTS[@]}" "$value"; do
        yesno "GPG encryption failed. Would you like to try again?"
      done
      value="//$file_name.gpg"
    fi
  fi

  meta_set "$key" "$value"

  while ! meta_render | $GPG -e "${GPG_RECIPIENT_ARGS[@]}" -o "$passfile" "${GPG_OPTS[@]}"; do
    yesno "GPG encryption failed. Would you like to try again?"
  done

  # The previous value is gone: delete its attachment, if it was one. Only a
  # value shaped like an attachment reference (//name.gpg) may delete a file,
  # and only inside the attachments dir.
  if [[ $previous_value =~ ^//[a-zA-Z0-9]+\.gpg$ ]]; then
    local old_path="$ATTACHMENTS/${previous_value#//}"
    rm -f "$old_path"
    if [[ -n $INNER_GIT_DIR ]]; then
      git -C "$INNER_GIT_DIR" rm -q --cached --ignore-unmatch "$old_path"
    fi
  fi

  # Add the encrypted attachment to git if it was created
  if [[ -n $file_name ]]; then
    git_add_file "$ATTACHMENTS/$file_name.gpg" "Add given attachment for $path to store."
  fi

  # Add the updated passfile file to git
  git_add_file "$passfile" "Edit metadata for $path."
}

# Execute `cmd_append` with all passed arguments
cmd_append "$@"
