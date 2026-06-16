# SSH Public Key Authentication Failure Troubleshooting Guide
## Common Root Causes & Fix Steps
1. **Check authorized_keys content**: Verify the exact public key string is present in `/home/<user>/.ssh/authorized_keys` (one line, no extra whitespace)
2. **Check permission chain (critical for StrictModes default policy)**:
   - User home dir: `chmod 755 /home/<user>` (must NOT be 777/other-writable, SSH blocks these for security)
   - .ssh directory: `chmod 700 /home/<user>/.ssh`
   - authorized_keys file: `chmod 600 /home/<user>/.ssh/authorized_keys`
3. **Check SSH server config**:
   - Ensure `PubkeyAuthentication yes` is set in `/etc/ssh/sshd_config`
   - Ensure `AuthorizedKeysFile .ssh/authorized_keys` is set (default if commented)
   - Restart sshd after config changes: `systemctl restart sshd`
4. **Verify client side**: Ensure private key permissions are 600, correct username/IP/port used.

## Verified Error Scenario
- Symptom: Correct public key added, still get `Permission denied (publickey)`
- Root cause: User home directory was 777 (other-writable), OpenSSH StrictModes (default enabled) rejected the authorized_keys file to prevent account hijacking
- Fix: `chmod 755 /home/<user>`