# Network-Accessible Container Services

Recipes for publishing container ports to the LAN via `ufw-docker`.
Server dual runtime / TLS background: [docs/docker.md](../docs/docker.md).

> **Note:** Examples use `192.168.1.0/24` as a placeholder subnet. Replace with
> your actual LAN subnet (e.g., `192.168.0.0/24`) as configured in your firewall rules.

## Overview

The Framework lab server can host containerized services (web apps, APIs, databases, etc.) that are accessible to other devices on your local network. The firewall is configured to safely expose only the ports you explicitly allow.

## Prerequisites

- Lab server setup completed (Ansible playbook has run)
- Docker installed and running
- `ufw-docker` integration installed (automatic via Ansible)
- Basic Docker knowledge

## How It Works

**The Problem:**
By default, Docker bypasses UFW firewall rules when you publish container ports. This means `docker run -p 8080:80` would expose port 8080 to the internet, even if UFW is set to deny incoming connections.

**The Solution:**
The `ufw-docker` script integrates Docker with UFW, ensuring that published container ports are only accessible when you explicitly allow them through the firewall.

## Quick Start Example

### 1. Start a Container with Published Port

```bash
# Run nginx web server
docker run -d --name my-web-app -p 8080:80 nginx

# Container is running but NOT accessible from network yet
```

### 2. Allow Network Access

```bash
# Allow access from local network (192.168.1.0/24)
sudo ufw-docker allow my-web-app 8080/tcp

# Or allow from specific IP only
sudo ufw-docker allow my-web-app 8080/tcp 192.168.1.50
```

### 3. Test Access

```bash
# From another device on your network
curl http://server-ip:8080

# Or open in browser
# http://server-ip:8080
```

### 4. Remove Access When Done

```bash
# Remove firewall rule
sudo ufw-docker delete allow my-web-app 8080/tcp

# Stop and remove container
docker stop my-web-app
docker rm my-web-app
```

## Common Use Cases

### Web Application

```bash
# Start web app
docker run -d --name webapp \
  -p 3000:3000 \
  -e NODE_ENV=production \
  my-web-app:latest

# Allow local network access
sudo ufw-docker allow webapp 3000/tcp

# Access from any device on network
# http://server-ip:3000
```

### Database Server

```bash
# Start PostgreSQL
docker run -d --name postgres \
  -p 5432:5432 \
  -e POSTGRES_PASSWORD=secure_password \
  -v postgres-data:/var/lib/postgresql/data \
  postgres:16

# Allow access from specific development machine only
sudo ufw-docker allow postgres 5432/tcp 192.168.1.100

# Connect from allowed machine
psql -h server-ip -U postgres
```

### API Service

```bash
# Start API server
docker run -d --name api-server \
  -p 8000:8000 \
  my-api:latest

# Allow local network access
sudo ufw-docker allow api-server 8000/tcp

# Test from network
curl http://server-ip:8000/api/health
```

### Development Server with GPU

```bash
# Start Jupyter notebook with GPU access
RENDER_GID=$(getent group render | cut -d: -f3)

docker run -d --name jupyter \
  --device /dev/kfd --device /dev/dri \
  --security-opt seccomp=unconfined \
  --group-add $RENDER_GID \
  -p 8888:8888 \
  rocm/pytorch:latest \
  jupyter notebook --ip=0.0.0.0 --allow-root

# Allow access from local network
sudo ufw-docker allow jupyter 8888/tcp

# Access from browser on any network device
# http://server-ip:8888
```

## Managing Firewall Rules

### List Container Rules

```bash
# Show all ufw-docker rules
sudo ufw-docker status

# Show standard UFW status
sudo ufw status numbered
```

### Allow Access Patterns

```bash
# Allow from entire local network
sudo ufw-docker allow container-name 8080/tcp

# Allow from specific IP
sudo ufw-docker allow container-name 8080/tcp 192.168.1.50

# Allow from IP range
sudo ufw-docker allow container-name 8080/tcp 192.168.1.100-192.168.1.110
```

### Remove Access

```bash
# Remove specific rule
sudo ufw-docker delete allow container-name 8080/tcp

# Remove all rules for a container
sudo ufw-docker delete container-name
```

### Reload Rules

```bash
# Reload UFW and ufw-docker rules
sudo ufw-docker reload
```

## Docker Compose Example

```yaml
# docker-compose.yml
version: '3.8'

services:
  web:
    image: nginx:latest
    container_name: my-web-service
    ports:
      - "8080:80"
    volumes:
      - ./html:/usr/share/nginx/html
    restart: unless-stopped

  api:
    image: my-api:latest
    container_name: my-api-service
    ports:
      - "8000:8000"
    environment:
      - DATABASE_URL=postgresql://postgres:5432/mydb
    restart: unless-stopped
```

```bash
# Start services
docker compose up -d

# Allow network access
sudo ufw-docker allow my-web-service 8080/tcp
sudo ufw-docker allow my-api-service 8000/tcp

# Check status
docker compose ps
sudo ufw-docker status
```

## Security Best Practices

### 1. Principle of Least Privilege

```bash
# Good: Allow specific IP
sudo ufw-docker allow container 8080/tcp 192.168.1.50

# Acceptable: Allow local network
sudo ufw-docker allow container 8080/tcp

# Avoid: Allowing all (defeats the purpose)
# Don't do this unless absolutely necessary
```

### 2. Use Strong Authentication

Always configure authentication in your containerized services:
- Database passwords
- API keys
- Web application login
- JWT tokens

### 3. Use TLS/SSL When Possible

```bash
# Example: nginx with TLS
docker run -d --name secure-web \
  -p 443:443 \
  -v /path/to/certs:/etc/nginx/certs \
  nginx:latest

sudo ufw-docker allow secure-web 443/tcp
```

### 4. Regular Updates

```bash
# Update container images regularly
docker pull nginx:latest
docker compose pull

# Recreate containers with new images
docker compose up -d --force-recreate
```

### 5. Monitor Access

```bash
# Check container logs
docker logs container-name

# Monitor UFW logs
sudo tail -f /var/log/ufw.log

# Check active connections
docker exec container-name netstat -an
```

## Troubleshooting

### Container Not Accessible

```bash
# 1. Check container is running
docker ps | grep container-name

# 2. Check port is published
docker port container-name

# 3. Check firewall rule exists
sudo ufw-docker status | grep container-name

# 4. Test from server itself
curl http://localhost:8080

# 5. Check UFW is enabled
sudo ufw status
```

### Wrong Port Exposed

```bash
# Remove old rule
sudo ufw-docker delete allow container-name 8080/tcp

# Stop container
docker stop container-name
docker rm container-name

# Start with correct port
docker run -d --name container-name -p 8081:80 nginx

# Add new rule
sudo ufw-docker allow container-name 8081/tcp
```

### Access from Internet Instead of Local Network

```bash
# Check your router isn't port forwarding
# Check container is bound to correct interface

# Verify rule is network-specific
sudo ufw status numbered
# Should show: 192.168.1.0/24 or specific IP
```

### ufw-docker Command Not Found

```bash
# Verify installation
ls -la /usr/local/bin/ufw-docker

# If missing, reinstall
sudo wget -O /usr/local/bin/ufw-docker \
  https://github.com/chaifeng/ufw-docker/raw/master/ufw-docker
sudo chmod +x /usr/local/bin/ufw-docker
sudo ufw-docker install
```

## Advanced: Multiple Networks

```bash
# Create custom Docker network
docker network create --subnet=172.20.0.0/16 app-network

# Run containers on custom network
docker run -d --name app1 \
  --network app-network \
  -p 8080:80 \
  nginx

# Firewall rules work the same
sudo ufw-docker allow app1 8080/tcp
```

## Cleanup

```bash
# Stop all containers
docker stop $(docker ps -q)

# Remove all containers
docker rm $(docker ps -aq)

# Remove all ufw-docker rules
sudo ufw-docker delete all

# Or remove specific container rules
sudo ufw-docker delete container-name
```

## Additional Resources

- [Docker Documentation](https://docs.docker.com/)
- [ufw-docker GitHub](https://github.com/chaifeng/ufw-docker)
- [UFW Documentation](https://help.ubuntu.com/community/UFW)
- [Technical Documentation](../docs/docker.md)

## Need Help?

Contact the server administrator or check the technical documentation in `docs/`.
