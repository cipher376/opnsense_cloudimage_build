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
  iso_url = "http://localhost:8000/OPNsense-26.1.6-dvd-amd64.iso.bz2"
  iso_checksum = "sha256:6ba3633d9c0f96d82c792015a45f4b8aac45ea8fa2bdba3c5e534d0c90a4f08c"
  
  # VM Configuration
  output_directory = "output_opnsense"
  shutdown_command = "echo '${var.root_password}' | sudo -S shutdown -p now"
  disk_size        = "10G"
  format           = "qcow2"
  headless         = false
  vm_name          = "opnsense-${var.opnsense_version}.qcow2" 

   qemu_binary = "/usr/bin/qemu-system-x86_64"

  # Network Configuration
  qemuargs = [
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

  # Disk Configuration
   # Single disk interface
  disk_interface = "virtio"

  # SSH Configuration (Keep this for provisioning)
  ssh_username     = "root"
  ssh_password     = var.root_password
  ssh_timeout      = "30m"
  ssh_handshake_attempts = "20"  
  ssh_host = "localhost"
  ssh_port = 2222
  
  # Boot Configuration 
  boot_wait = "1m"
  boot_command = [
    # Wait for login page
      "<wait20>",

    # Enter default credentials
    "root",
    "<enter>",
    "<wait2>",
    "${var.root_password}",
    "<enter>",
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
  # PHASE 4: Configure LAN (Static IP)
  # ============================================
    # Select LAN (usually option 2)
    "2",
    "<enter>",
    "<wait2>",

    # Enter the interface number
    "2",
    "<enter>",
    "<wait2>",

    # Configure IPv4 address WAN interface via DHCP
    "Y",
    "<enter>",
    "<wait2>",

    # No IPv6 on WAN
    "n",
    "<enter>",
    "<wait2>",

    # Enter new IPv6, press [ENTER] for NONE
    "<enter>",
    "<wait2>",

    # Accept defaults for Web UI
    "<enter>",
    "<wait2>",

    "<enter>",
    "<wait2>",

    "<enter>",
    "<wait20>",


  # ============================================
  # PHASE 5: Set Root Password
  # ============================================
  # Option 3: Reset root password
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
  "8",
  "<enter>",
  "<wait3>",
  
  # Enable SSH at boot
  "echo 'sshd_enable=YES' >> /etc/rc.conf",
  "<enter>",
  "<wait2>",
  
  # Configure SSH for key-only auth
  "echo 'PermitRootLogin prohibit-password' >> /etc/ssh/sshd_config",
  "<enter>",
  "<wait2>",

  # ALSO allow password auth temporarily for Packer
  "echo 'PasswordAuthentication yes' >> /etc/ssh/sshd_config",
  "<enter>",
  "<wait2>",
  
  # Start SSH service
  "service sshd start",
  "<enter>",
  "<wait10>",
  
  # Exit shell
  "exit",
  "<enter>",
  "<wait3>",

  # ============================================
  # PHASE 7: Final Cleanup
  # ============================================
  # Option 5: Reboot
  "5",
  "<enter>",
  "<wait2>",
  
  # Confirm reboot
  "y",
  "<enter>",
  "<wait60>"
  ]
}

build {
  sources = ["source.qemu.opnsense"]

  provisioner "shell" {
    inline = [
      # Wait for system to stabilize
      "sleep 10",
      
      # Update packages
      "pkg update",
      "pkg upgrade -y",
      
      # Install cloud-init for OpenStack metadata
      "pkg install -y cloud-init",
      "sysrc cloudinit_enable=YES",
      
      # Configure cloud-init for OpenStack
      "cat > /usr/local/etc/cloud/cloud.cfg.d/10_openstack.cfg << EOF",
      "datasource_list: [ OpenStack ]",
      "datasource:",
      "  OpenStack:",
      "    metadata_urls: ['http://169.254.169.254/openstack/latest/meta_data.json']",
      "    timeout: 10",
      "    retries: 5",
      "EOF",
      
      # Enable SSH
      "sysrc sshd_enable=YES",
      "echo 'PermitRootLogin prohibit-password' >> /etc/ssh/sshd_config",
      "echo 'PasswordAuthentication no' >> /etc/ssh/sshd_config",
      
      # Configure firewall to allow SSH from anywhere (temporary, will be overridden by cloud-init)
      "cp /tmp/config.xml /conf/config.xml || true",
      
      # Disable web GUI on WAN (security)
     "[ -f /conf/config.xml ] && sed -i '' 's/<webgui><listen-ip>.*/<webgui><listen-ip>192.168.1.1<\\/listen-ip>/' /conf/config.xml || echo 'Config file not found'",
      
      # Set hostname
      "sysrc hostname=opnsense-cloud",
      
      # Cleanup
      "rm -rf /tmp/*",
      "history -c",
      
      # Create build info
      "echo 'OPNsense image built on $(date)' > /etc/build_info",
      "echo 'Version: ${var.opnsense_version}' >> /etc/build_info",
      
      # Zero out free space for better compression
      "dd if=/dev/zero of=/EMPTY bs=1M || true",
      "rm -f /EMPTY"
    ]
  }
}
