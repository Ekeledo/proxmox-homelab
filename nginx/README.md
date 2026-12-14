# Reverse proxy + local DNS

`grafana.home` resolves through AdGuard Home and is proxied by Nginx Proxy Manager.

1. **AdGuard Home** → Filters → DNS rewrites: `grafana.home` → NPM container IP. Make sure the rewrite is enabled.
2. **Nginx Proxy Manager** → Proxy Hosts → Add: domain `grafana.home`, `http` → Grafana container IP, port `3000`,
   Block Common Exploits + Websockets Support on.

## Fix: NPM "Internal Error" on save

OpenResty in the NPM LXC failed its config test because `/tmp/nginx/body` did not exist after a reboot:

```bash
mkdir -p /tmp/nginx/body
echo 'd /tmp/nginx/body 0755 root root -' > /etc/tmpfiles.d/npm-nginx.conf
systemctl restart openresty
```

After the fix, re-save the proxy host once so NPM writes `/data/nginx/proxy_host/<id>.conf`.
