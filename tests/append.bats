#!/usr/bin/env bats

load test_helper/common

setup_file()    { common_setup_file; }
teardown_file() { common_teardown_file; }
setup()         { common_setup; }

@test "append without a key prints usage" {
  run pass append Test/Service
  assert_success
  assert_output --partial "Usage:"
}

@test "append to a missing entry fails" {
  run pass append Nope/Missing username myuser
  assert_failure
  assert_output --partial "Nope/Missing is not in the password store"
}

@test "append rejects sneaky paths" {
  run pass append ../outside username myuser
  assert_failure
  assert_output --partial "sneaky path"
}

@test "append prompts for the value when none is given" {
  run pass append Test/Service username <<< "prompted"
  assert_success

  run pass meta Test/Service username
  assert_output "prompted"
}

@test "append keeps the password and free text outside the metadata" {
  pass insert -m Test/Notes <<< $'pw\nfree text' >/dev/null
  pass append Test/Notes username myuser

  run pass show Test/Notes
  assert_line --index 0 "pw"
  assert_line --index 1 "free text"
  assert_line --index 2 "⊥"
  assert_line --index -1 "⊤"
}

@test "replacing an existing key asks first; declining keeps the old value" {
  pass append Test/Service username old

  run pass append Test/Service username new <<< "n"
  assert_failure

  run pass meta Test/Service username
  assert_output "old"
}

@test "replacing an existing key after confirming" {
  pass append Test/Service username old

  run pass append Test/Service username new <<< "y"
  assert_success

  run pass meta Test/Service username
  assert_output "new"
}

@test "declining the attachment stores the path as a plain value" {
  echo "data" > "$BATS_TEST_TMPDIR/file.txt"

  run pass append Test/Service doc "$BATS_TEST_TMPDIR/file.txt" <<< "n"
  assert_success

  run pass meta Test/Service doc
  assert_output "$BATS_TEST_TMPDIR/file.txt"
  assert [ ! -d "$PASSWORD_STORE_DIR/.attachments" ]
}

@test "replacing an attachment removes the old encrypted file" {
  echo "v1" > "$BATS_TEST_TMPDIR/v1.txt"
  echo "v2" > "$BATS_TEST_TMPDIR/v2.txt"
  pass append Test/Service doc "$BATS_TEST_TMPDIR/v1.txt" <<< "y"

  run pass append Test/Service doc "$BATS_TEST_TMPDIR/v2.txt" <<< $'y\ny'
  assert_success

  run ls "$PASSWORD_STORE_DIR/.attachments"
  assert_equal "${#lines[@]}" 1
}

@test "attachments are committed in a git store" {
  pass git init >/dev/null
  echo "data" > "$BATS_TEST_TMPDIR/file.txt"

  run pass append Test/Service doc "$BATS_TEST_TMPDIR/file.txt" <<< "y"
  assert_success

  run git -C "$PASSWORD_STORE_DIR" log --format=%s -2
  assert_line --index 0 "Edit metadata for Test/Service."
  assert_line --index 1 "Add given attachment for Test/Service to store."
}

@test "custom delimiters and attachments dir are honoured" {
  export PASSWORD_STORE_META_START_DELIMITER="BEGIN-META"
  export PASSWORD_STORE_META_END_DELIMITER="END-META"
  export PASSWORD_STORE_ATTACHMENTS_DIR="$BATS_TEST_TMPDIR/attach"
  echo "data" > "$BATS_TEST_TMPDIR/file.txt"

  pass append Test/Service username myuser
  pass append Test/Service doc "$BATS_TEST_TMPDIR/file.txt" <<< "y"

  run pass show Test/Service
  assert_line "BEGIN-META"
  assert_line "END-META"
  refute_line "⊥"
  run ls "$BATS_TEST_TMPDIR/attach"
  assert_equal "${#lines[@]}" 1

  run pass meta Test/Service username
  assert_output "myuser"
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

@test "replacing a plain value with a file deletes nothing else" {
  echo "keep" > "$BATS_TEST_TMPDIR/keep.txt"
  echo "new" > "$BATS_TEST_TMPDIR/new.txt"
  pass append Test/Service keep "$BATS_TEST_TMPDIR/keep.txt" <<< "y"
  pass append Test/Service glob '*'
  pass append Test/Service escape '../.gpg-id'

  run pass append Test/Service glob "$BATS_TEST_TMPDIR/new.txt" <<< $'y\ny'
  assert_success
  run pass append Test/Service escape "$BATS_TEST_TMPDIR/new.txt" <<< $'y\ny'
  assert_success

  assert [ -f "$PASSWORD_STORE_DIR/.gpg-id" ]
  run ls "$PASSWORD_STORE_DIR/.attachments"
  assert_equal "${#lines[@]}" 3
}

@test "replacing an attachment with a plain value removes the old file" {
  echo "data" > "$BATS_TEST_TMPDIR/file.txt"
  pass append Test/Service doc "$BATS_TEST_TMPDIR/file.txt" <<< "y"

  run pass append Test/Service doc plain <<< "y"
  assert_success

  run pass meta Test/Service doc
  assert_output "plain"
  run ls -A "$PASSWORD_STORE_DIR/.attachments"
  assert_output ""
}

@test "append keeps comments, other lines and text after the block" {
  pass insert -m Test/Mixed <<< $'pw\n⊥\n# comment\nuser: old\n\nurl: x\n⊤\ntrailing note' >/dev/null

  run pass append Test/Mixed user new <<< "y"
  assert_success

  run pass show Test/Mixed
  assert_output "$(printf '%s\n' pw ⊥ '# comment' 'user: new' '' 'url: x' ⊤ 'trailing note')"
}

@test "append rejects keys the line format cannot store" {
  for key in 'a:b' ' lead' 'trail ' '#comment'; do
    run pass append Test/Service "$key" value
    assert_failure
    assert_output --partial "invalid key"
  done
}

@test "append rejects multi-line values" {
  run pass append Test/Service note $'line1\nline2: injected'
  assert_failure
  assert_output --partial "single line"

  run pass meta Test/Service line2
  assert_failure
}

@test "refused appends leave no attachment behind" {
  pass append Test/Service doc plain
  echo "data" > "$BATS_TEST_TMPDIR/file.txt"

  run pass append Test/Service doc "$BATS_TEST_TMPDIR/file.txt" <<< "n"
  assert_failure
  assert [ ! -d "$PASSWORD_STORE_DIR/.attachments" ]
}
