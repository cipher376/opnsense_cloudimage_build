cat > /usr/local/etc/rc.syshook.d/early/01-boot-config.sh << 'EOF'
#!/bin/sh
# ==============================================================================
# OPNsense OpenStack Dynamic Config Processor (Optimized Omni-Engine)
# ==============================================================================

LOG_FILE="/var/log/opnsense-dynamic-config.log"
exec >> "$LOG_FILE" 2>&1

echo "========================================================================"
echo "OPNsense Dynamic Config Processor Initiated: $(date)"
echo "========================================================================"

# ------------------------------------------------------------------------------
# FORK TO BACKGROUND: Instantly unblocks the OPNsense core boot lifecycle
# ------------------------------------------------------------------------------
(
    # Re-verify background subshell logging integrity
    exec >> "$LOG_FILE" 2>&1

    KEYS_PROVISIONED=0
    USERDATA_EXECUTED=0
    MNT_DEV=""

    # Structural directory setup
    mkdir -p /root/.ssh
    chmod 700 /root/.ssh

    echo "⏳ Allowing storage and hypervisor device paths to stabilize..."
    sleep 3

    # --------------------------------------------------------------------------
    # MODE A: CONFIG-DRIVE DISCOVERY & CONSOLIDATED EXTRACTION (Primary)
    # --------------------------------------------------------------------------
    MNT_DIR="/media/configdrive"
    mkdir -p "$MNT_DIR"

    echo "🔍 Scanning hardware blocks for attached Config Drives..."
    for dev in /dev/cd0 /dev/da0 /dev/acd0 /dev/vtbd0; do
        if [ -e "$dev" ]; then
            echo "  Testing block mount target: $dev"
            if mount -t cd9660 "$dev" "$MNT_DIR" >/dev/null 2>&1 || mount -t msdosfs "$dev" "$MNT_DIR" >/dev/null 2>&1; then
                MNT_DEV="$dev"
                echo "  ✅ Config drive successfully mounted from: $dev"
                
                # Consolidated single-pass PHP processing for speed and memory efficiency
                if [ -f "$MNT_DIR/openstack/latest/meta_data.json" ]; then
                    echo "  📄 Processing structured meta_data.json..."
                    
                    php << 'PHPSCRIPT'
<?php
require_once 'config.inc';
require_once 'system.inc';
global $config;

$raw_json = @file_get_contents("/media/configdrive/openstack/latest/meta_data.json");
$json = json_decode($raw_json, true);

if ($json) {
    // 1. Core Public SSH Key Extraction & Validation
    $key_count = 0;
    if (isset($json["public_keys"]) && is_array($json["public_keys"])) {
        foreach ($json["public_keys"] as $name => $content) {
            if (preg_match('/^(ssh-|ecdsa-|sk-ssh-)/', trim($content))) {
                file_put_contents("/root/.ssh/authorized_keys", trim($content) . "\n", FILE_APPEND);
                $key_count++;
            }
        }
    }
    error_log($key_count > 0 ? "  ✓ Native PHP: Extracted $key_count valid SSH key(s)." : "  ⚠️ Native PHP: No valid keys found.");

    // 2. Persistent Hostname Injection into OPNsense XML Core
    if (isset($json["hostname"]) && !empty($json["hostname"])) {
        $parts = explode('.', $json["hostname"], 2);
        $config['system']['hostname'] = $parts[0];
        if (isset($parts[1])) {
            $config['system']['domain'] = $parts[1];
        }
        
        // Write cleanly to config.xml database & execute dynamic system update
        write_config();
        system_hostname_configure();
        error_log("  ✓ Native PHP: Persistent system hostname mapped to: " . $json["hostname"]);
    }

    // 3. Persistent Custom Metadata Tracking (Preserves values via OPNsense internal arrays)
    if (isset($json["meta"]) && is_array($json["meta"])) {
        if (!isset($config['system']['openstack_meta']) || !is_array($config['system']['openstack_meta'])) {
            $config['system']['openstack_meta'] = [];
        }
        foreach ($json["meta"] as $key => $value) {
            $config['system']['openstack_meta'][$key] = $value;
        }
        write_config();
        error_log("  ✓ Native PHP: Flushed metadata items safely to system configuration XML.");
    }
}
PHPSCRIPT
                    chmod 600 /root/.ssh/authorized_keys
                    KEYS_PROVISIONED=1
                fi
                
                # Process User-Data Payload Execution
                if [ -f "$MNT_DIR/openstack/latest/user_data" ]; then
                    echo "  📄 Executing custom user_data script payload..."
                    cp "$MNT_DIR/openstack/latest/user_data" /tmp/openstack_user_data
                    chmod +x /tmp/openstack_user_data
                    
                    /bin/sh /tmp/openstack_user_data > /var/log/openstack_userdata.log 2>&1
                    USERDATA_EXECUTED=1
                    
                    rm -f /tmp/openstack_user_data
                    echo "  ✅ User-data script environment runtime complete."
                fi
                break
            fi
        fi
    done

    # --------------------------------------------------------------------------
    # MODE B: NETWORK METADATA ENDPOINT (Asynchronous Fallback)
    # --------------------------------------------------------------------------
    if [ $KEYS_PROVISIONED -eq 0 ] || [ $USERDATA_EXECUTED -eq 0 ]; then
        echo "🌐 MODE B: Falling back to link-local network metadata endpoint..."
        echo "  ⏳ Allowing interface routing layers to finish binding links (12s)..."
        sleep 12

        # Network Key Fetch
        if [ $KEYS_PROVISIONED -eq 0 ]; then
            echo "  🔑 Sampling metadata routing nodes for public identity keys..."
            RETRIES=10
            while [ $RETRIES -gt 0 ]; do
                fetch -T 5 -q -o /tmp/ssh_key http://169.254.169.254/latest/meta-data/public-keys/0/openssh-key 2>/dev/null
                if [ $? -eq 0 ] && [ -s /tmp/ssh_key ]; then
                    if grep -qE '^(ssh-|ecdsa-|sk-ssh-)' /tmp/ssh_key; then
                        cat /tmp/ssh_key >> /root/.ssh/authorized_keys
                        chmod 600 /root/.ssh/authorized_keys
                        KEYS_PROVISIONED=1
                        echo "  ✅ SSH keys successfully bound via link-local endpoint."
                        rm -f /tmp/ssh_key
                        break
                    fi
                fi
                rm -f /tmp/ssh_key 2>/dev/null
                RETRIES=$((RETRIES - 1))
                [ $RETRIES -gt 0 ] && sleep 3
            done
        fi

        # Network User-Data Fetch
        if [ $USERDATA_EXECUTED -eq 0 ]; then
            echo "  📄 Streaming user-data payload across network bridge..."
            RETRIES=10
            while [ $RETRIES -gt 0 ]; do
                fetch -T 5 -q -o /tmp/openstack_user_data http://169.254.169.254/latest/user-data 2>/dev/null
                if [ $? -eq 0 ] && [ -s /tmp/openstack_user_data ]; then
                    chmod +x /tmp/openstack_user_data
                    /bin/sh /tmp/openstack_user_data > /var/log/openstack_userdata.log 2>&1
                    USERDATA_EXECUTED=1
                    echo "  ✅ User-data payload safely executed from network stream."
                    rm -f /tmp/openstack_user_data
                    break
                fi
                rm -f /tmp/openstack_user_data 2>/dev/null
                RETRIES=$((RETRIES - 1))
                sleep 3
            done
        fi
    fi

    # --------------------------------------------------------------------------
    # RESOURCE CLEANUP & SYSTEM STATUS METRICS
    # --------------------------------------------------------------------------
    echo ""
    echo "📊 Dynamic Configuration Execution Metrics Summary:"
    echo "  - Public Keys Injected: $([ $KEYS_PROVISIONED -eq 1 ] && echo 'SUCCESS' || echo 'FAILED')"
    echo "  - Custom User-Script Run: $([ $USERDATA_EXECUTED -eq 1 ] && echo 'SUCCESS' || echo 'FAILED')"

    if [ -n "$MNT_DEV" ] && mount | grep -q "$MNT_DIR"; then
        echo "  🧹 Dismounting config drive blocks..."
        umount "$MNT_DIR" 2>/dev/null
    fi

    # Unconditional Self-Destruct to preserve system purity on subsequent reboots
    rm -f /usr/local/etc/rc.syshook.d/early/01-boot-config.sh
    echo "========================================================================"
    echo "✅ Dynamic Config Processor Lifecycle Finished: $(date)"
    echo "========================================================================"
) &

echo "========================================================================"
echo "✅ Foreground processing bypassed. Worker running asynchronously (PID: $!)"
echo "========================================================================"
EOF

chmod +x /usr/local/etc/rc.syshook.d/early/01-boot-config.sh