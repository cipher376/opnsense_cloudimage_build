# Variables for customization
variable "opnsense_version" {
  type    = string
  default = "26.1.6"
}

variable "root_password" {
  type      = string
  default   = "opnsense"
  sensitive = true
}

packer {
  required_plugins {
    qemu = {
      source  = "github.com/hashicorp/qemu"
      version = "~> 1.0"
    }
  }
}

source "qemu" "opnsense" {
  iso_url      = "http://localhost:8000/OPNsense-26.1.6-dvd-amd64.iso"
  #.bz  hash 6ba3633d9c0f96d82c792015a45f4b8aac45ea8fa2bdba3c5e534d0c90a4f08c
  iso_checksum = "sha256:19f8cf0e68d5fa15144b33e72723af32f2bccb025ea48aa42803330c434cc570" 
  

  # iso_url = "http://localhost:8000/OPNsense-25.7-dvd-amd64.iso"
  # iso_checksum = "sha256:36ec856ad34d1a497e9edd19183ac2b63aa3f9bb9ff7e7ff7cdc93d319a3ec2c" 

  
  # VM Configuration
  output_directory = "output_opnsense"
  disk_size        = "15G"
  format           = "qcow2"
  headless         = false
  vm_name          = "opnsense-${var.opnsense_version}.qcow2" 
  qemu_binary      = "/usr/bin/qemu-system-x86_64"

  # Root has native shutdown powers in FreeBSD; no sudo needed
  shutdown_command = "shutdown -p now"

  # Network Configuration (6 NICs mapping to your topology)
  qemuargs = [
    ["-m", "4096M"],
    ["-smp", "2"],
    ["-cpu", "host"],
    ["-netdev", "user,id=net0,hostfwd=tcp::2222-:22"],
    ["-device", "virtio-net-pci,netdev=net0,mac=52:54:00:00:00:10"],
    ["-netdev", "user,id=net1,net=192.168.101.0/24"],
    ["-device", "virtio-net-pci,netdev=net1,mac=52:54:00:00:00:01"],
    ["-netdev", "user,id=net2,net=192.168.102.0/24"],
    ["-device", "virtio-net-pci,netdev=net2,mac=52:54:00:00:00:02"],
    ["-netdev", "user,id=net3,net=192.168.103.0/24"],
    ["-device", "virtio-net-pci,netdev=net3,mac=52:54:00:00:00:03"],
    ["-netdev", "user,id=net4,net=192.168.104.0/24"],
    ["-device", "virtio-net-pci,netdev=net4,mac=52:54:00:00:00:04"],
    ["-netdev", "user,id=net5,net=192.168.105.0/24"],
    ["-device", "virtio-net-pci,netdev=net5,mac=52:54:00:00:00:05"]
  ]

  disk_interface = "virtio"

  # SSH Configuration for Packer Provisioner Link
  communicator           = "ssh"
  ssh_username           = "root"
  ssh_password           = var.root_password
  ssh_timeout            = "30m"
  # ssh_handshake_attempts = "50"  
  ssh_port               = "2222"
  ssh_host               = "localhost"
  
  # Force Packer to not use dynamic ports
  ssh_disable_agent_forwarding = true
  skip_nat_mapping             = true

  # Boot Orchestration Script
  boot_wait = "70s"
  boot_command = [
  # ============================================
  # PHASE 1: Installation
  # ============================================
    # # Log in to the Live ISO installer wizard
    # "installer<enter>",
    # "<wait3s>",
    # "opnsense<enter>",
    # "<wait5s>",

    # # Walk through Guided Disk Installation
    # "<enter>",      # Accept default Keymap
    # "<wait3s>",

    # "<enter>",      # Select "Guided Installation"
    # "<wait5s>",

    # "<enter>",      # Select Stripe Virtual device type
    # "<wait3s>",

    # " <enter>",     # Select target drive (vtbd0)
    # "<wait3s>",

    # "y<enter>",     # Confirm destruction of virtual drive data
    # "<wait270s>",      # Wait for file extraction and installation progress
 
    # "<enter>",     # Exit
    # "<wait3s>",   

    # "<enter>",     # Continue
    # "<wait3s>",   

    # # Handle Installation Finish Options
    # "r<enter>", # Move selection down to "Change Root Password"
    # "<wait3s>",
    # "${var.root_password}<enter>",
    # "<wait3s>",
    # "${var.root_password}<enter>",
    # "<wait20s>",
    # "c<enter>",  # Move back up to "Complete Installation and Reboot"
    # "<wait3s>",
    # "r<enter>", # Reboot now
    # "<wait70s>",
  #==================Installation Complete=============================




  # ============================================
  # PHASE 2: Login and Configuration
  # ============================================
    # Enter default credentials
    "root<enter>",
    "<wait2>",
    "${var.root_password}<enter>",
    "<wait3>",

    # --- INTERFACE ASSIGNMENT ---
    # Option 1: Assign interfaces
    "1",
    "<enter>",
    "<wait3>",
    
    # Question: "Do you want to configure LAGGs?" - Answer NO
    "N",
    "<enter>",
    "<wait2>",
    
    # Question: "Do you want to configure VLANs?" - Answer NO
    "N",
    "<enter>",
    "<wait2>",
    
    #  WAN interface
    "vtnet0",
    "<enter>",
    "<wait2>",
    
    #  LAN interface 
    "vtnet1",
    "<enter>",
    "<wait2>",

    # Nothing for other interfaces
    "<enter>",
    "<wait2>",
    
    # Confirm assignment
    "y",
    "<enter>",
    "<wait20>",


  # ============================================
  # PHASE 3: Configure WAN (DHCP)
  # ============================================
    # Option 2: Configure interface IPs
    "2",
    "<enter>",
    "<wait2>",
    
    # Select WAN interface
    "2",
    "<enter>",
    "<wait2>",
    
    # Configure WAN via DHCP
    "Y",
    "<enter>",
    "<wait2>",
    
    # No IPv6 on WAN
    "n",
    "<enter>",
    "<wait2>",

    # WAN IPv6, press [ENTER] for none:
    "<enter>",
    "<wait2>",

    # change HTTPS to HTTP
    "N",
    "<enter>",
    "<wait2>",
    
    # Generate new self-signed certificate
    "y",
    "<enter>",
    "<wait2>",

    # Restore Web Gui access default
    "y",
    "<enter>",
    "<wait2>",

    # Confirm
    "<enter>",
    "<wait20>",




  # ============================================
  # PHASE 5: Set Root Password
  # ============================================
  "3",
  "<enter>",
  "<wait3>",
  
  # Root user login behaviour change, Proceed?
  "y",
  "<enter>",
  "<wait3>",
  
  # New password
  "${var.root_password}",
  "<enter>",
  "<wait2>",
  
  # Confirm password
  "${var.root_password}",
  "<enter>",
  "<wait20>",

  # ============================================
  # PHASE 6: Enable SSH
  # ============================================
  # Option 8: Shell
    "8<enter>",
    "<wait3>",

  # Stop ssh 
  "configctl openssh stop<enter>",
  "<wait3>",


  # Clear all keys 
  "rm -rf /root/.ssh<enter>",
  "<wait5>",

  "mkdir -p /root/.ssh<enter>",
  "<wait3>",
  
  "chmod 700 /root/.ssh <Enter>",
  "<wait2>",
  
  "touch /root/.ssh/authorized_keys <Enter>",
  "<wait2>",

  "chmod 600 /root/.ssh/authorized_keys <Enter>",
  "<wait2>",


  # Enable SSH via OPNsense config file
    "cat > /tmp/ssh.xml << EOF",
    "<enter>",
    "  <ssh>",
    "<enter>",
    "   <enabled>1</enabled>",
    "<enter>",
    "   <port>22</port>",
    "<enter>",
    "   <permitrootlogin>1</permitrootlogin>",
    "<enter>",
    "   <passwordauth>1</passwordauth>",
    "<enter>",
    " </ssh>",
    "<enter>",
    "EOF",
    "<enter>",
    "<wait2>",
  
  # Insert into config.xml
    "sed -i '' -e '/<system>/r /tmp/ssh.xml' /conf/config.xml",
    "<enter>",
    "<wait3>",


  # Configure keys
    "rm -f /usr/local/etc/ssh/ssh_host_* <Enter>",
    "<wait2>",

  # Regenerate ssh keys 
    "ssh-keygen -t rsa -N \"\" -f /usr/local/etc/ssh/ssh_host_rsa_key",
    "<enter>",
    "<wait5>",

    "ssh-keygen -t ecdsa -N \"\" -f /usr/local/etc/ssh/ssh_host_ecdsa_key",
    "<enter>",
    "<wait5>",

    "ssh-keygen -t ed25519 -N \"\" -f /usr/local/etc/ssh/ssh_host_ed25519_key",
    "<enter>",
    "<wait5>",

  # Enforce strict permissions
    "chmod 600 /usr/local/etc/ssh/ssh_host_*_key",
    "<enter>",
    "<wait2>",

    "chmod 644 /usr/local/etc/ssh/ssh_host_*_key.pub",
    "<enter>",
    "<wait2>",

    


  # Temporary stop the firewall 
    "sh -c 'while :; do pfctl -d&&sleep 10; done >/dev/null 2>&1 &' <Enter>",
    "<wait2>",

    
    "pkg upgrade -fy<enter>",
    "<wait7m>",

    "opnsense-update -fk<enter>",
    "<wait3m>",

  # Start SSH service using OPNsense configctl
    "configctl openssh restart",
    "<enter>",
    "<wait5>",
  
  # Verify SSH is running
    "sockstat -4l | grep ssh",
    "<enter>",
    "<wait2>",
  
  # Exit shell
    "exit",
    "<enter>",
    "<wait3>",

  ]
}

build {
  sources = ["source.qemu.opnsense"]

  provisioner "shell" {

    execute_command = "chmod +x {{.Path}}; env {{.Vars}} /bin/sh {{.Path}}"

    inline = [
      "sleep 5",

      # 1. Safe System Updates (Using official OPNsense repo wrappers)
      "opnsense-update -p",

      # 1. Create the native OPNsense early boot hook directory
      "mkdir -p /usr/local/etc/rc.syshook.d/start || true",

      # 2. Write the dynamic key-fetching boot script
      "cat > /usr/local/etc/rc.syshook.d/start/99-ssh-keys << EOF",
      "#!/bin/sh",
      "# Ensure the target SSH directory exists with locked-down permissions",
      "mkdir -p /root/.ssh",
      "chmod 700 /root/.ssh",
      "",
      "# OpenStack takes a moment to assign DHCP. We retry fetching for up to 60 seconds.",
      "RETRIES=30",
      "while [ $RETRIES -gt 0 ]; do",
      "  # Pull the raw text key straight from the EC2-compatible metadata mapping",
      "  fetch -T 3 -q -o /tmp/ssh_key http://169.254.169.254/latest/meta-data/public-keys/0/openssh-key 2>/dev/null",
      "  if [ $? -eq 0 ] && [ -s /tmp/ssh_key ]; then",
      "    cat /tmp/ssh_key >> /root/.ssh/authorized_keys",
      "    chmod 600 /root/.ssh/authorized_keys",
      "    rm -f /tmp/ssh_key",
      "    echo 'Metadata key injected successfully.'",
      "    break",
      "  fi",
      "  RETRIES=$((RETRIES - 1))",
      "  sleep 2",
      "done",
      "EOF",

      # 3. Make the boot hook executable
      "chmod +x /usr/local/etc/rc.syshook.d/start/99-ssh-keys",

      # 4. Lock down SSH security using CORRECT OPNsense path
      "sed -i '' 's/#PermitRootLogin.*/PermitRootLogin prohibit-password/' /etc/ssh/sshd_config",
      "sed -i '' 's/#PasswordAuthentication.*/PasswordAuthentication no/' /etc/ssh/sshd_config",

      # Enforce fallback lines if they are completely missing
      "grep -q '^PermitRootLogin' /etc/ssh/sshd_config || echo 'PermitRootLogin prohibit-password' >> /etc/ssh/sshd_config",
      "grep -q '^PasswordAuthentication' /etc/ssh/sshd_config || echo 'PasswordAuthentication no' >> /etc/ssh/sshd_config",

      # 5. Make the SSH configuration file strictly system-immutable
      "chflags schg /etc/ssh/sshd_config",

      # 6. Clear traces and maximize compression
      "rm -rf /tmp/*",
      "history -c",
      "dd if=/dev/zero of=/EMPTY bs=1M 2>/dev/null || true",
      "rm -f /EMPTY",

      # Final filesystem sync
      "sync"
    ]
  }
}