# pass-meta

A [pass](https://www.passwordstore.org/) extension for keeping structured metadata (usernames, URLs, TOTP secrets, attached files) inside your password entries.

Metadata lives in a YAML document between `⊥` and `⊤` delimiters at the end of the entry. Everything outside the delimiters, including the password on the first line, is left untouched, so entries keep working with `pass show`, `pass -c` and other tools.

```
S3cr3tP4ssw0rd
this is a free-form note
⊥
{
  "username": "mtdb",
  "url": "https://example.com"
}
⊤
```

## Features

- `pass append` adds or updates a key in an entry's metadata.
- `pass meta` prints a key or copies it to the clipboard.
- **Nested keys:** `db.host` reads and writes `{"db": {"host": …}}`.
- **TOTP:** the `otp` key holds a base32 secret, and `pass meta` prints the current 6-digit code.
- **Attachments:** files are encrypted into the store and opened with the system viewer.
- Works with git-backed stores (each change is committed) and with per-folder `.gpg-id` recipients.

## Requirements

- [pass](https://www.passwordstore.org/) 1.7 or later (for extension support)
- [yq](https://github.com/kislyuk/yq), **the Python one** (a jq wrapper), not the Go `yq` by mikefarah. Check with `yq --version`: it should print a jq version.
- `oathtool`, for TOTP
- `xdg-open` on Linux, or `open` on macOS, for attachments

**Debian / Ubuntu**

```bash
sudo apt install pass yq oathtool
```

**macOS** (Homebrew's `yq` formula is the Go one, so install `python-yq` instead)

```bash
brew install pass python-yq oath-toolkit
```

**Any platform** (with pip)

```bash
pip install yq   # needs jq installed
```

## Installation

1. From a clone of this repository, copy the extensions into your store's extension folder:

   ```bash
   make install
   ```

   This installs `append.bash` and `meta.bash` as executables into `$PASSWORD_STORE_DIR/.extensions` (default `~/.password-store/.extensions`). To install somewhere else, run `make install EXTENSIONS_DIR=/path/to/dir`. Run it again after pulling updates, and use `make uninstall` to remove them.

2. Enable user extensions, for example in your shell profile:

   ```bash
   export PASSWORD_STORE_ENABLE_EXTENSIONS=true
   ```

## Usage

```
pass append pass-name key-name [value|file-path]
    Add or update a key in the entry's metadata. Asks for the value if
    none is given, and asks before replacing an existing key. If the
    value is a path to an existing file, offers to attach it.

pass meta pass-name key-name [--clip,-c]
    Print the key's value, or copy it to the clipboard with --clip.
    Attachments are decrypted to a temporary file and opened;
    TOTP keys print the current code.
```

### Add and read metadata

```console
$ pass append Super/Secret username mtdb
$ pass append Super/Secret url https://example.com
$ pass meta Super/Secret username
mtdb
$ pass meta -c Super/Secret username
Copied username to clipboard. Will clear in 45 seconds.
```

Values can contain spaces, quotes and backslashes; quote them as you would for any shell command.

### Nested keys

A dot in the key name creates or reads a nested key:

```console
$ pass append Super/Secret db.user admin
$ pass append Super/Secret db.host localhost
$ pass meta Super/Secret db.host
localhost
```

### TOTP

```console
$ pass append Super/Secret otp JBSWY3DPEHPK3PXP
$ pass meta Super/Secret otp
456123
```

The secret must be base32. To use a different key name, set `PASSWORD_STORE_TOTP_KEY_IDENTIFIER`.

### Attachments

```console
$ pass append Super/Secret passport ~/scans/passport.pdf
You want to attach the file? [y/N] y
$ pass meta Super/Secret passport
Press [Enter] after you have finished viewing the file.
```

The file is encrypted for the same recipients as the entry and stored as `.attachments/<random>.gpg`. The metadata keeps only a reference such as `//sFDuY8jez8H2rful.gpg`. When you view it, the decrypted copy is written to pass's secure temporary folder and deleted when you press Enter. Replacing or overwriting an attachment key deletes the old encrypted file.

Answer `N` to store the path itself as a plain value instead.

### Editing by hand

`pass edit` works fine. Inside the delimiters you can write any YAML:

```
S3cr3tP4ssw0rd
⊥
username: mtdb
urls:
  - https://example.com
  - https://example.org
⊤
```

Note that `pass append` rewrites the whole block as JSON (which is also valid YAML), so YAML comments and formatting are not preserved after the next append.

## Configuration

| Variable | Default | Description |
| --- | --- | --- |
| `PASSWORD_STORE_META_START_DELIMITER` | `⊥` | Line that opens the metadata block |
| `PASSWORD_STORE_META_END_DELIMITER` | `⊤` | Line that closes the metadata block |
| `PASSWORD_STORE_ATTACHMENTS_DIR` | `$PASSWORD_STORE_DIR/.attachments` | Where encrypted attachments are stored |
| `PASSWORD_STORE_TOTP_KEY_IDENTIFIER` | `otp` | Key name treated as a TOTP secret |

The standard pass variables (`PASSWORD_STORE_DIR`, `PASSWORD_STORE_CLIP_TIME`, `PASSWORD_STORE_GPG_OPTS`, …) are honoured as usual.

## Development

The tests use [bats-core](https://github.com/bats-core/bats-core), included as git submodules. They run the real `pass`, `gpg`, `yq` and `oathtool` against a throwaway GPG home and password store, so your own keys and store are never touched.

```bash
git clone --recurse-submodules <repo-url>   # or: git submodule update --init
make test    # run the test suite
make lint    # run shellcheck on the scripts and tests
make install # copy the extensions into your password store
```

Run a single file or filter tests by name:

```bash
tests/bats/bin/bats tests/append.bats
tests/bats/bin/bats tests --filter otp
```

## License

GPL-2.0, see [LICENSE](LICENSE).
