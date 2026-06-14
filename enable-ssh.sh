#!/bin/sh
# Enable SSH on OPNsense

# Add SSH config using printf (avoids sed issues)
printf '\n  <ssh>\n    <enabled>1</enabled>\n    <port>22</port>\n    <permitrootlogin>1</permitrootlogin>\n    <passwordauth>1</passwordauth>\n  </ssh>\n' >> /conf/config.xml

# Fix the XML structure (move SSH tag inside system)
sed -i '' -e 's/<\/system>/  <\/system>/' /conf/config.xml
sed -i '' -e '/<\/system>/i\
  <ssh>\
    <enabled>1</enabled>\
    <port>22</port>\
    <permitrootlogin>1</permitrootlogin>\
    <passwordauth>1</passwordauth>\
  </ssh>\
' /conf/config.xml

# Start SSH
configctl openssh restart