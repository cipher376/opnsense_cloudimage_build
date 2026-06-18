#!/bin/sh
# Fetch SSH key from OpenStack metadata
mkdir -p /root/.ssh
chmod 700 /root/.ssh

RETRIES=30
while [ $RETRIES -gt 0 ]; do
  fetch -T 3 -q -o /tmp/ssh_key http://169.254.169.254/latest/meta-data/public-keys/0/openssh-key 2>/dev/null
  if [ $? -eq 0 ] && [ -s /tmp/ssh_key ]; then
    cat /tmp/ssh_key >> /root/.ssh/authorized_keys
    chmod 600 /root/.ssh/authorized_keys
    rm -f /tmp/ssh_key
    echo 'Metadata key injected successfully.'
    break
  fi
  RETRIES=$((RETRIES - 1))
  sleep 2
done