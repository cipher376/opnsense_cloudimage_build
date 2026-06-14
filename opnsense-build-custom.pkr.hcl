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
  iso_url      = "http://localhost:8000/OPNsense-26.1.6-dvd-amd64.iso.bz2"
  iso_checksum = "sha256:6ba3633d9c0f96d82c792015a45f4b8aac45ea8fa2bdba3c5e534d0c90a4f08c"
  
  # VM Configuration
  output_directory = "output_opnsense"
  disk_size        = "10G"
  format           = "qcow2"
  headless         = false
  vm_name          = "opnsense-${var.opnsense_version}.qcow2" 
  qemu_binary      = "/usr/bin/qemu-system-x86_64"

  # Root has native shutdown powers in FreeBSD; no sudo needed
  shutdown_command = "shutdown -p now"

  # Network Configuration (6 NICs mapping to your topology)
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
  # Enable KVM hardware acceleration
  accelerator = "kvm"

  disk_interface = "virtio"

  # SSH Configuration for Packer Provisioner Link
  ssh_username           = "root"
  ssh_password           = var.root_password
  ssh_timeout            = "30m"
  ssh_handshake_attempts = "50"  
  ssh_host               = "127.0.0.1"
  ssh_port               = 2222
  
  # Boot Orchestration Script
  boot_wait = "90s"
  boot_command = [
    # 1. Log in to the Live ISO installer wizard
    "installer<enter>",
    "<wait2s>",
    "opnsense<enter>",
    "<wait5s>",

    # 2. Walk through Guided Disk Installation
    "<enter>",      # Accept default Keymap
    "<wait2s>",

    "<enter>",      # Select "Guided Installation"
    "<wait10s>",

    "<enter>",      # Select Filesystem (UFS)
    "<wait2s>",

    "<enter>",      # Select Stripe Virtual device type
    "<wait2s>",
  
    " <enter>",     # Select target drive (vtbd0)
    "<wait2s>",

    "y<enter>",     # Confirm destruction of virtual drive data
    "<wait5m>",      # Wait for file extraction and installation progress
 
    # "<enter>",     # Exit
    # "<wait3s>",   

    # "<enter>",     # Continue
    # "<wait3s>",   


    # 3. Handle Installation Finish Options
    "r<enter>", # Move selection down to "Change Root Password"
    "<wait2s>",
    "${var.root_password}<enter>",
    "<wait2s>",
    "${var.root_password}<enter>",
    "<wait30s>",
    "c<enter>",  # Move back up to "Complete Installation and Reboot"
    "<wait2s>",
    "r<enter>", # Reboot now
    "<wait2s>",
    

    # 4. First Boot Sequence from the newly written Hard Disk
    "<wait1m>",    # Wait for the machine to safely cycle down and reboot

    "cron<enter>",     # Starting Cron Service
    "<wait3s>",
     
    "n<enter>",     # VLAN Configuration prompt -> NO
    "<wait3s>",
    
    "vtnet0<enter>",# WAN Interface Assignment -> vtnet0 (Maps to net0)
    "<wait3s>",
    
    "vtnet1<enter>",# LAN Interface Assignment -> vtnet1 (Maps to net1)
    "<wait3s>",
    "<enter>",      # Optional Interfaces Assignment -> Skip by hitting Enter
    "<wait3s>",
    "y<enter>",     # Confirm interface assignments and write settings
    "<wait60s>",    # Wait for full network service initialization daemon load

    # 5. Access Console Shell to open Packer's Backdoor
    "root<enter>",
    "<wait2s>",
    "${var.root_password}<enter>",
    "<wait5s>",
    "8<enter>",     # Select option 8 from the menu to drop to Shell
    "<wait3s>",

    # 6. Bypass the default WAN firewall rules and spin up SSH
    "pfctl -d<enter>", # Drop packet filtering temporarily so Packer can connect
    "<wait2s>",
    "sed -i '' 's/#PermitRootLogin no/PermitRootLogin yes/' /etc/ssh/sshd_config<enter>",
    "<wait2s>",
    "service sshd onestart<enter>"
  ]
}

build {
  sources = ["source.qemu.opnsense"]

  provisioner "shell" {
    inline = [
      "sleep 5",
      
      # Core Package updates
      "pkg update",
      "pkg upgrade -y",
      
      # Install OpenStack deployment metadata engine
      "pkg install -y cloud-init",
      "sysrc cloudinit_enable=YES",
      
      # Configure Cloud-Init Metadata target
      "mkdir -p /usr/local/etc/cloud/cloud.cfg.d",
      "echo 'datasource_list: [ OpenStack ]' > /usr/local/etc/cloud/cloud.cfg.d/10_openstack.cfg",
      "echo 'datasource:' >> /usr/local/etc/cloud/cloud.cfg.d/10_openstack.cfg",
      "echo '  OpenStack:' >> /usr/local/etc/cloud/cloud.cfg.d/10_openstack.cfg",
      "echo '    metadata_urls: [\"http://169.254.169.254/openstack/latest/meta_data.json\"]' >> /usr/local/etc/cloud/cloud.cfg.d/10_openstack.cfg",
      "echo '    timeout: 10' >> /usr/local/etc/cloud/cloud.cfg.d/10_openstack.cfg",
      "echo '    retries: 5' >> /usr/local/etc/cloud/cloud.cfg.d/10_openstack.cfg",
      
      # Lock down SSH security definitions for production use
      "sysrc sshd_enable=YES",
      "sed -i '' 's/PermitRootLogin yes/PermitRootLogin prohibit-password/' /etc/ssh/sshd_config",
      "sed -i '' 's/PasswordAuthentication yes/PasswordAuthentication no/' /etc/ssh/sshd_config",
      
      # Configure Host identity rules
      "sysrc hostname=opnsense-cloud",
      
      # Clear traces and maximize block device zero-space storage compression
      "rm -rf /tmp/*",
      "history -c",
      "dd if=/dev/zero of=/EMPTY bs=1M || true",
      "rm -f /EMPTY"
    ]
  }
}