#!/bin/bash

# shellcheck source=meta-common.sh
source "$(dirname "${BASH_SOURCE[0]}")/meta-common.sh"

TOTP_KEY_IDENTIFIER="${PASSWORD_STORE_TOTP_KEY_IDENTIFIER:-otp}"
OS="$(uname)"

cmd_meta_usage() {
  cat <<- EOF
Usage:
    $PROGRAM meta pass-name key-name [--clip,-c]
        Show the key's value, or copy it to the clipboard with --clip.
        Attachments are opened with the system viewer; TOTP keys print
        the current code.
EOF
  exit 0
}

# Main function to handle `meta` command
cmd_meta() {
  local opts clip=0  # Default clipboard flag to 0 (not copying to clipboard)

  # Parse command-line options, allowing `--clip` or `-c` for clipboard copy
  opts=$($GETOPT -o c -l clip -n "$PROGRAM" -- "$@")
  local err=$?
  eval set -- "$opts"   

  # Process options
  while true; do case $1 in
    -c|--clip) clip=1; shift ;;
    --) shift; break ;;
  esac done

  # Show usage if there’s an error in parsing
  [[ $err -ne 0 ]] && die "Usage: $PROGRAM $COMMAND [--clip,-c] [pass-name]"

  # Extract arguments
  local path="$1"
  local key="$2"
  local passfile="$PREFIX/$path.gpg"

  # Ensure path does not contain sneaky elements (such as ../)
  check_sneaky_paths "$path"

  # Check if the password file exists
  if [[ ! -f $passfile ]]; then
    die "Error: $path is not in the password store."
  elif [[ -z $key ]]; then
    cmd_meta_usage
  fi

  # Decrypt the password file to retrieve its contents
  local content secret
  content="$($GPG -d "${GPG_OPTS[@]}" "$passfile")" || die "Decryption failed"

  # Look the key up in the metadata block
  meta_parse "$content"
  secret=$(meta_get "$key") || die "Error: $key is not in the password file."

  handle_secret "$secret" "$key" "$path" "$clip"
}

handle_secret() {
  local secret="$1"
  local key="$2"
  local path="$3"
  local clip="$4"

  # Manage special cases where the secret start with //, indicating an embedded file, or the key is otp, which signifies a TOTP code
  if [[ "$secret" =~ ^//[a-zA-Z0-9]+\.gpg$ ]]; then
    # If key points to an encrypted file (starts with `//`)
    local encrypted_file="$ATTACHMENTS/${secret#//}"
    tmpdir # Set up secure temporary directory ($SECURE_TMPDIR)
    local tmp_file
    tmp_file="$(mktemp -u "$SECURE_TMPDIR/XXXXXX")-${path//\//-}"
    $GPG -d -o "$tmp_file" "${GPG_OPTS[@]}" "$encrypted_file" || exit 1
    open_file "$tmp_file"
    read -r -p "Press [Enter] after you have finished viewing the file."
    rm -f "$tmp_file"
    exit 0
  elif [[ "$key" == "$TOTP_KEY_IDENTIFIER" ]]; then
    # Generate a TOTP code if the key is identified as a TOTP key
    command -v oathtool &>/dev/null || die "Error: oathtool is required for TOTP codes."
    secret=$(oathtool --base32 --totp "$secret") || exit 1
  fi

  # Output or copy the secret based on `clip` flag
  if [[ $clip -eq 0 ]]; then
    printf '%s\n' "$secret"  # Output to terminal
  else
    clip "$secret" "$key" # Copy to clipboard
  fi
}

open_file() {
    local file="$1"
    if [[ "$OS" == "Linux" ]]; then
        xdg-open "$file"
    elif [[ "$OS" == "Darwin" ]]; then
      case "$(file -b --mime-type "$file" | cut -d'/' -f1)" in
        image) open -a Preview "$file" ;;
        text) open -a TextEdit "$file" ;;
        application) open -a Preview "$file" ;;  # pdf
        *) echo "Unsupported filetype." ;;
      esac
    else
        echo "Unsupported OS: $OS"
        exit 1
    fi
}

# Execute `cmd_meta` with all passed arguments
cmd_meta "$@"
