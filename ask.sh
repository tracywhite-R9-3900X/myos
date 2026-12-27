dnf -y -q install setools-console 2>&1 | tail -1
sesearch -A -s thumb_t -c dir -p add_name | grep -v "domain_type" | head -30; echo ==; sesearch -T -s thumb_t | head -20; echo ==; matchpathcon /home/x/.cache/thumbnails /home/x/.cache /run/user/1000 /home/x/.cache/thumbnails/normal 2>/dev/null; echo ==; sesearch -A -s thumb_t -t user_tmp_t | head
