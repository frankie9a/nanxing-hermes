# Nginx Server Name Interception Pitfall

## Symptom

You added a `location /new-path/` block to `default` server, but requests to `http://1.2.3.4/new-path/` still return 404 (or get routed to wrong service).

## Root Cause

Another nginx config file (often in `sites-enabled/`) has a `server_name` that matches the IP address:

```nginx
# /etc/nginx/sites-enabled/mtb-dashboard.conf
server {
    listen 80;
    server_name mtb.beichen001.cloud 1.12.253.209;  # ← IP match!
    ...
}
```

Nginx matches `server_name` BEFORE `default_server`. Even though `default` has `server_name _;` and `listen 80 default_server;`, the IP-matched server block wins and handles the request.

## Diagnosis

```bash
# 1. List ALL server blocks listening on port 80
grep -rn "listen.*80" /etc/nginx/sites-enabled/ /etc/nginx/conf.d/

# 2. Check which server_name matches your IP
grep -rn "server_name.*<YOUR_IP>" /etc/nginx/sites-enabled/

# 3. Test with debug header to see which server responds
curl -s -I http://<IP>/path 2>&1 | grep -i "server:\|x-debug"
```

## Fix

Add the location block to **all** server blocks that could match the IP:

```bash
# For each matching server, insert:
sudo sed -i '/listen 80;/a\
\
    location /new-path/ {\
        proxy_pass http://127.0.0.1:PORT/;\
    }' /etc/nginx/sites-enabled/FILE.conf

# Test
sudo nginx -t && sudo systemctl reload nginx
```

## Verification

```bash
# Should return 200 (not 404, not 301)
curl -s -o /dev/null -w "%{http_code}" http://<IP>/new-path/file
```

## Prevention

- After adding a location to `default`, always test with the IP as Host
- Use `curl -v http://<IP>/path` to see which server handles the request
- Check all `sites-enabled/*` for `server_name` that match the IP before deploying
