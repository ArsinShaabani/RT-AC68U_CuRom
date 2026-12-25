#!/bin/sh
# ArsinHub 1-Click Router Config Backup CGI Endpoint

echo "Content-Type: application/json; charset=utf-8"
echo "Cache-Control: no-store"
echo ""

if [ -x /usr/bin/arsin-backup ]; then
	/usr/bin/arsin-backup --json
else
	echo '{"ok":false,"error":"arsin-backup not installed"}'
fi
