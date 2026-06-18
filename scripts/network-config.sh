#!/bin/sh
# OPNsense network interface configuration
echo '==> Running network interface configuration...'

sleep 10

# WAN Interface - vtnet0
/usr/local/sbin/opnsense-shell interfaces assign WAN vtnet0
/usr/local/sbin/opnsense-shell interfaces set WAN ipaddr 10.10.1.2
/usr/local/sbin/opnsense-shell interfaces set WAN subnet 28
/usr/local/sbin/opnsense-shell interfaces set WAN gateway 10.10.1.1
/usr/local/sbin/opnsense-shell interfaces set WAN ipv6 disabled
/usr/local/sbin/opnsense-shell interfaces configure WAN
ifconfig vtnet0 inet 172.16.20.250 netmask 255.255.255.0 alias

# Service Network - vtnet1
/usr/local/sbin/opnsense-shell interfaces assign SERVICENET vtnet1
/usr/local/sbin/opnsense-shell interfaces set SERVICENET ipaddr 10.10.1.17
/usr/local/sbin/opnsense-shell interfaces set SERVICENET subnet 28
/usr/local/sbin/opnsense-shell interfaces set SERVICENET ipv6 disabled
/usr/local/sbin/opnsense-shell interfaces configure SERVICENET

# Cluster Network - vtnet2
/usr/local/sbin/opnsense-shell interfaces assign CLUSTERNET vtnet2
/usr/local/sbin/opnsense-shell interfaces set CLUSTERNET ipaddr 10.10.1.65
/usr/local/sbin/opnsense-shell interfaces set CLUSTERNET subnet 26
/usr/local/sbin/opnsense-shell interfaces set CLUSTERNET ipv6 disabled
/usr/local/sbin/opnsense-shell interfaces configure CLUSTERNET

# Application Network - vtnet3
/usr/local/sbin/opnsense-shell interfaces assign APPNET vtnet3
/usr/local/sbin/opnsense-shell interfaces set APPNET ipaddr 10.10.1.129
/usr/local/sbin/opnsense-shell interfaces set APPNET subnet 25
/usr/local/sbin/opnsense-shell interfaces set APPNET ipv6 disabled
/usr/local/sbin/opnsense-shell interfaces configure APPNET

# Set default gateway
/usr/local/sbin/opnsense-shell system set-gateway WAN_GW 10.10.1.1
/usr/local/sbin/opnsense-shell system set-default-gateway WAN_GW

# Restart services
/etc/rc.d/netif restart
/etc/rc.d/routing restart

echo 'Network configuration complete.'