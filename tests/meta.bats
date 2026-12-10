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
