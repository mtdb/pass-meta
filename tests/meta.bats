#!/usr/bin/env bats

load test_helper/common

setup_file()    { common_setup_file; }
teardown_file() { common_teardown_file; }
setup()         { common_setup; }

@test "append then read a key" {
  run pass append Test/Service username myuser
  assert_success

  run pass meta Test/Service username
  assert_success
  assert_output "myuser"
}

@test "otp key prints a 6-digit TOTP code" {
  pass append Test/Service otp JBSWY3DPEHPK3PXP

  run pass meta Test/Service otp
  assert_success
  assert_output --regexp '^[0-9]{6}$'
}

@test "file attachment is encrypted and opened" {
  echo "secret data" > "$BATS_TEST_TMPDIR/cert.txt"
  stub uname 'echo Linux'
  stub xdg-open 'cat "$1"'

  run pass append Test/Service mycert "$BATS_TEST_TMPDIR/cert.txt" <<< "y"
  assert_success

  run pass meta Test/Service mycert <<< ""
  assert_success
  assert_output --partial "secret data"
}

@test "append to a git store commits only the entry, no phantom attachment" {
  pass git init >/dev/null

  run pass append Test/Service username myuser
  assert_success
  refute_output --partial "fatal"
  refute_output --partial "attachment"
  run git -C "$PASSWORD_STORE_DIR" log -1 --format=%s
  assert_output "Edit metadata for Test/Service."
}

@test "append honours the .gpg-id of the entry's folder" {
  pass init -p Team other@example.com >/dev/null
  pass insert -m Team/Service <<< "teampw" >/dev/null

  run pass append Team/Service username teamuser
  assert_success

  other_sub="$(gpg --with-colons --list-keys other@example.com | awk -F: '/^sub/ { print $5 }')"
  run recipients_of "$PASSWORD_STORE_DIR/Team/Service.gpg"
  assert_output "$other_sub"
}

@test "values with spaces and quotes round-trip" {
  run pass append Test/Service note 'hello "world" it'"'"'s me'
  assert_success

  run pass meta Test/Service note
  assert_output 'hello "world" it'"'"'s me'
}

@test "value cannot inject a yq expression" {
  pass append Test/Service username myuser
  run pass append Test/Service note 'x" | .username="pwned'
  assert_success

  run pass meta Test/Service username
  assert_output "myuser"
  run pass meta Test/Service note
  assert_output 'x" | .username="pwned'
}

@test "keys with dashes work" {
  run pass append Test/Service api-key abc123
  assert_success

  run pass meta Test/Service api-key
  assert_success
  assert_output "abc123"
}

@test "dotted keys address nested metadata" {
  pass append Test/Service db.user admin
  pass append Test/Service db.host localhost

  run pass meta Test/Service db.user
  assert_output "admin"
  run pass meta Test/Service db.host
  assert_output "localhost"
}

@test "backslashes in the password and values are preserved" {
  pass insert -m Test/Backslash <<< 'p\tw\nrd' >/dev/null

  run pass append Test/Backslash path 'C:\new\temp'
  assert_success

  run pass meta Test/Backslash path
  assert_output 'C:\new\temp'
  run pass show Test/Backslash
  assert_line --index 0 'p\tw\nrd'
}

@test "meta on an entry without metadata fails" {
  run pass meta Test/Service username
  assert_failure
  assert_output --partial "username is not in the password file"
}

@test "meta reports decryption failures" {
  echo "not a gpg file" > "$PASSWORD_STORE_DIR/Test/Service.gpg"

  run pass meta Test/Service username
  assert_failure
  assert_output --partial "Decryption failed"
}
