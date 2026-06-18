cat > /usr/local/etc/rc.syshook.d/early/01-boot-config.sh << 'EOF'
#!/bin/sh
# ==============================================================================
# OPNsense OpenStack Dynamic Config Processor
# ==============================================================================
# This script processes dynamic configuration from:
#   1. Config Drive (mounted ISO/block device) - Primary method
#   2. Network Metadata Endpoint (169.254.169.254) - Fallback
#
# It executes user_data scripts and injects SSH keys dynamically
# ==============================================================================

# ------------------------------------------------------------------------------
# LOGGING SETUP
# ------------------------------------------------------------------------------
LOG_FILE="/var/log/opnsense-dynamic-config.log"
exec >> "$LOG_FILE" 2>&1

echo "========================================="
echo "OPNsense Dynamic Config Processor Started: $(date)"
echo "========================================="

# ------------------------------------------------------------------------------
# STATE TRACKING
# ------------------------------------------------------------------------------
KEYS_PROVISIONED=0
USERDATA_EXECUTED=0
MNT_DEV=""

# Ensure SSH directory exists
mkdir -p /root/.ssh
chmod 700 /root/.ssh

echo "⏳ Allowing storage and hypervisor device paths to initialize..."
sleep 3

# ------------------------------------------------------------------------------
# MODE A: CONFIG-DRIVE DISCOVERY & EXTRACTION (Primary)
# ------------------------------------------------------------------------------
# Config drive is a small ISO or block device attached by OpenStack
# Location: /openstack/latest/meta_data.json and /openstack/latest/user_data
# ------------------------------------------------------------------------------
MNT_DIR="/media/configdrive"
mkdir -p "$MNT_DIR"

echo "🔍 Scanning for attached Config Drives..."
for dev in /dev/cd0 /dev/da0 /dev/acd0 /dev/vtbd0; do
    if [ -e "$dev" ]; then
        echo "  Testing: $dev"
        if mount -t cd9660 "$dev" "$MNT_DIR" >/dev/null 2>&1 || mount -t msdosfs "$dev" "$MNT_DIR" >/dev/null 2>&1; then
            MNT_DEV="$dev"
            echo "  ✅ Config drive mounted from: $dev"
            
            # ------------------------------------------------------------------
            # Extract SSH Keys from Config Drive
            # ------------------------------------------------------------------
            if [ -f "$MNT_DIR/openstack/latest/meta_data.json" ]; then
                echo "  📄 Processing SSH keys from meta_data.json..."
                
                php -r '
                    $json = json_decode(@file_get_contents("/media/configdrive/openstack/latest/meta_data.json"), true);
                    $key_count = 0;
                    if (isset($json["public_keys"]) && is_array($json["public_keys"])) {
                        foreach ($json["public_keys"] as $name => $content) {
                            // Validate SSH key format
                            if (strpos($content, "ssh-") === 0 || 
                                strpos($content, "ecdsa-") === 0 || 
                                strpos($content, "ssh-ed25519") === 0) {
                                file_put_contents("/root/.ssh/authorized_keys", trim($content) . "\n", FILE_APPEND);
                                $key_count++;
                            }
                        }
                    }
                    if ($key_count > 0) {
                        error_log("✅ Extracted $key_count SSH key(s) from config drive");
                    } else {
                        error_log("⚠️ No valid SSH keys found in config drive");
                    }
                '
                chmod 600 /root/.ssh/authorized_keys
                KEYS_PROVISIONED=1
            else
                echo "  ⚠️ No meta_data.json found on config drive"
            fi
            
            # ------------------------------------------------------------------
            # Execute User-Data from Config Drive
            # ------------------------------------------------------------------
            if [ -f "$MNT_DIR/openstack/latest/user_data" ]; then
                echo "  📄 Executing user_data from config drive..."
                
                # Copy and execute user_data script
                cp "$MNT_DIR/openstack/latest/user_data" /tmp/openstack_user_data
                chmod +x /tmp/openstack_user_data
                
                # Execute with logging
                /bin/sh /tmp/openstack_user_data > /var/log/openstack_userdata.log 2>&1
                USERDATA_EXECUTED=1
                
                rm -f /tmp/openstack_user_data
                echo "  ✅ User-data executed from config drive"
            else
                echo "  ⚠️ No user_data found on config drive"
            fi
            
            # ------------------------------------------------------------------
            # OPTIONAL: Extract Additional Dynamic Configuration
            # ------------------------------------------------------------------
            # You can add more config extraction here
            # Example: Extract network config from meta_data.json
            if [ -f "$MNT_DIR/openstack/latest/meta_data.json" ]; then
                # Extract instance metadata
                php -r '
                    $json = json_decode(@file_get_contents("/media/configdrive/openstack/latest/meta_data.json"), true);
                    
                    // Example: Extract hostname
                    if (isset($json["hostname"])) {
                        file_put_contents("/etc/hostname", $json["hostname"] . "\n");
                        echo "Hostname configured from config drive\n";
                    }
                    
                    // Example: Extract custom metadata
                    if (isset($json["meta"]) && is_array($json["meta"])) {
                        foreach ($json["meta"] as $key => $value) {
                            // Set custom configuration variables
                            putenv("OPNSENSE_CONFIG_$key=$value");
                            echo "Custom config set: $key=$value\n";
                        }
                    }
                '
            fi
            
            # Don't unmount yet - keep it mounted in case other processes need it
            # We'll unmount at the end after all processing is complete
            break
        fi
    fi
done

# ------------------------------------------------------------------------------
# MODE B: NETWORK METADATA ENDPOINT (Fallback)
# ------------------------------------------------------------------------------
# If config drive wasn't available, try the OpenStack metadata endpoint
# Endpoint: http://169.254.169.254/latest/
# ------------------------------------------------------------------------------
if [ $KEYS_PROVISIONED -eq 0 ] || [ $USERDATA_EXECUTED -eq 0 ]; then
    
    echo "🌐 MODE B: Using network metadata endpoint (fallback)..."
    echo "  ⏳ Waiting for network to be ready..."
    sleep 12

    # --------------------------------------------------------------------------
    # Fetch SSH Keys from Metadata Endpoint
    # --------------------------------------------------------------------------
    if [ $KEYS_PROVISIONED -eq 0 ]; then
        echo "  🔑 Fetching SSH keys from metadata endpoint..."
        RETRIES=10
        while [ $RETRIES -gt 0 ]; do
            fetch -T 5 -q -o /tmp/ssh_key http://169.254.169.254/latest/meta-data/public-keys/0/openssh-key 2>/dev/null
            if [ $? -eq 0 ] && [ -s /tmp/ssh_key ]; then
                # Validate SSH key format
                if head -1 /tmp/ssh_key | grep -qE '^(ssh-|ecdsa-|sk-ssh-)'; then
                    cat /tmp/ssh_key >> /root/.ssh/authorized_keys
                    chmod 600 /root/.ssh/authorized_keys
                    rm -f /tmp/ssh_key
                    KEYS_PROVISIONED=1
                    echo "  ✅ SSH keys fetched from metadata endpoint"
                    break
                fi
            fi
            rm -f /tmp/ssh_key 2>/dev/null
            RETRIES=$((RETRIES - 1))
            [ $RETRIES -gt 0 ] && sleep 3
        done
        [ $KEYS_PROVISIONED -eq 0 ] && echo "  ⚠️ Failed to fetch SSH keys from metadata endpoint"
    fi

    # --------------------------------------------------------------------------
    # Fetch and Execute User-Data from Metadata Endpoint
    # --------------------------------------------------------------------------
    if [ $USERDATA_EXECUTED -eq 0 ]; then
        echo "  📄 Fetching user-data from metadata endpoint..."
        RETRIES=10
        while [ $RETRIES -gt 0 ]; do
            fetch -T 5 -q -o /tmp/openstack_user_data http://169.254.169.254/latest/user-data 2>/dev/null
            if [ $? -eq 0 ] && [ -s /tmp/openstack_user_data ]; then
                chmod +x /tmp/openstack_user_data
                /bin/sh /tmp/openstack_user_data > /var/log/openstack_userdata.log 2>&1
                rm -f /tmp/openstack_user_data
                USERDATA_EXECUTED=1
                echo "  ✅ User-data executed from metadata endpoint"
                break
            fi
            RETRIES=$((RETRIES - 1))
            sleep 3
        done
        [ $USERDATA_EXECUTED -eq 0 ] && echo "  ⚠️ Failed to fetch user-data from metadata endpoint"
    fi
fi

# ------------------------------------------------------------------------------
# VERIFICATION & SUMMARY
# ------------------------------------------------------------------------------
echo ""
echo "📊 Dynamic Configuration Summary:"
echo "  - SSH Keys Provisioned: $([ $KEYS_PROVISIONED -eq 1 ] && echo '✅ YES' || echo '❌ NO')"
echo "  - User-Data Executed: $([ $USERDATA_EXECUTED -eq 1 ] && echo '✅ YES' || echo '❌ NO')"

# ------------------------------------------------------------------------------
# CLEANUP
# ------------------------------------------------------------------------------
# Unmount config drive if it was mounted
if [ -n "$MNT_DEV" ] && mount | grep -q "$MNT_DIR"; then
    echo "  🧹 Unmounting config drive..."
    umount "$MNT_DIR" 2>/dev/null
fi

# Optionally remove this script after execution
# Uncomment to enable self-destruction
# rm -f /usr/local/etc/rc.syshook.d/early/01-boot-config.sh

echo "========================================="
echo "✅ Dynamic Config Processor Complete: $(date)"
echo "========================================="