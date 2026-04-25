import os
import shutil
import subprocess
import tempfile
import pytest

@pytest.fixture(scope="session")
def setup_env():
    # Create temp dirs
    gnupg_home = tempfile.mkdtemp()
    pass_store = tempfile.mkdtemp()
    
    # Ensure correct permissions for GNUPGHOME
    os.chmod(gnupg_home, 0o700)
    
    # Generate GPG key
    gpg_conf = """%echo Generating a basic OpenPGP key
Key-Type: RSA
Key-Length: 2048
Subkey-Type: RSA
Subkey-Length: 2048
Name-Real: Pass Meta Test
Name-Email: test@example.com
Expire-Date: 0
%no-protection
%commit
%echo done
"""
    gpg_conf_path = os.path.join(gnupg_home, "gen-key-script")
    with open(gpg_conf_path, "w") as f:
        f.write(gpg_conf)
        
    subprocess.run(["gpg", "--batch", "--gen-key", gpg_conf_path], env={"GNUPGHOME": gnupg_home}, check=True)
    
    # Initialize pass
    env = os.environ.copy()
    env["GNUPGHOME"] = gnupg_home
    env["PASSWORD_STORE_DIR"] = pass_store
    env["PASSWORD_STORE_ENABLE_EXTENSIONS"] = "true"
    
    subprocess.run(["pass", "init", "test@example.com"], env=env, check=True)
    
    # Setup extensions
    extensions_dir = os.path.join(pass_store, ".extensions")
    os.makedirs(extensions_dir, exist_ok=True)
    
    repo_root = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
    
    shutil.copy(os.path.join(repo_root, "append.bash"), os.path.join(extensions_dir, "append.bash"))
    shutil.copy(os.path.join(repo_root, "meta.bash"), os.path.join(extensions_dir, "meta.bash"))
    os.chmod(os.path.join(extensions_dir, "append.bash"), 0o755)
    os.chmod(os.path.join(extensions_dir, "meta.bash"), 0o755)
    
    yield env
    
    # Cleanup
    shutil.rmtree(gnupg_home)
    shutil.rmtree(pass_store)


def test_append_and_meta(setup_env):
    env = setup_env
    # Add a base password
    p = subprocess.Popen(["pass", "insert", "-m", "Test/Service"], stdin=subprocess.PIPE, env=env)
    p.communicate(b"mypassword\n")
    
    # Append meta
    subprocess.run(["pass", "append", "Test/Service", "username", "myuser"], env=env, check=True)
    
    # Read meta
    res = subprocess.run(["pass", "meta", "Test/Service", "username"], env=env, capture_output=True, text=True, check=True)
    assert res.stdout.strip() == "myuser"

def test_totp(setup_env):
    env = setup_env
    p = subprocess.Popen(["pass", "insert", "-m", "Test/TOTP"], stdin=subprocess.PIPE, env=env)
    p.communicate(b"mypassword\n")
    
    subprocess.run(["pass", "append", "Test/TOTP", "otp", "JBSWY3DPEHPK3PXP"], env=env, check=True)
    
    res = subprocess.run(["pass", "meta", "Test/TOTP", "otp"], env=env, capture_output=True, text=True, check=True)
    # oathtool outputs a 6 digit number
    assert len(res.stdout.strip()) == 6
    assert res.stdout.strip().isdigit()

def test_file_attachment(setup_env):
    env = setup_env
    p = subprocess.Popen(["pass", "insert", "-m", "Test/File"], stdin=subprocess.PIPE, env=env)
    p.communicate(b"mypassword\n")
    
    # Create a dummy file
    with tempfile.NamedTemporaryFile(mode="w", delete=False) as f:
        f.write("secret data")
        temp_path = f.name
        
    # Append the file. We need to mock 'yes' to 'You want to attach the file? [y/N]'
    p = subprocess.Popen(["pass", "append", "Test/File", "mycert", temp_path], stdin=subprocess.PIPE, env=env)
    p.communicate(b"y\n")
    assert p.returncode == 0
    
    # Mock xdg-open
    dummy_bin = tempfile.mkdtemp()
    with open(os.path.join(dummy_bin, "xdg-open"), "w") as f:
        f.write("#!/bin/bash\ncat \"$1\"\n")
    os.chmod(os.path.join(dummy_bin, "xdg-open"), 0o755)
    
    env_mocked = env.copy()
    env_mocked["PATH"] = f"{dummy_bin}:{env.get('PATH', '')}"
    # Set OS to Linux to force xdg-open code path, just in case
    # wait, OS is fetched using `uname` in meta.bash. Let's mock uname too.
    with open(os.path.join(dummy_bin, "uname"), "w") as f:
        f.write("#!/bin/bash\necho Linux\n")
    os.chmod(os.path.join(dummy_bin, "uname"), 0o755)
    
    p = subprocess.Popen(["pass", "meta", "Test/File", "mycert"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True, env=env_mocked)
    out, _ = p.communicate(input="\n")
    
    assert "secret data" in out
    
    os.unlink(temp_path)
    shutil.rmtree(dummy_bin)
