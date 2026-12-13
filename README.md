# 个人主页 Docker 部署实践

一个用纯 HTML 写的个人简介页，包含单容器运行和 Nginx 反向代理两容器 Compose 两种部署方式。

- 单容器地址：`http://localhost:12312`
- Compose 代理地址：`http://localhost:12312`
- 页面截图：[docs/screenshot.png](docs/screenshot.png)

> **端口说明**：按修改后的作业要求，单容器和 Compose 代理都使用 `12312`。两者不能同时启动，否则会争抢同一个宿主机端口；练习单容器时先删掉 `profile-web`，再运行 Compose。

![访问截图](docs/screenshot.png)

## 项目结构

```text
lab_homepage/
├── index.html              # 个人主页
├── Dockerfile              # 自定义 Nginx 镜像
├── compose.yaml            # web + proxy 两个服务
├── proxy/
│   └── default.conf        # 反向代理配置
├── docs/
│   └── screenshot.png      # 访问截图
├── .dockerignore
└── README.md
```

## 一、快速运行

### 方式 A：单容器（任务三）

```bash
docker build -t profile-web:1.0.0 .
docker run -d --name profile-web -p 12312:80 profile-web:1.0.0
```

浏览器打开 `http://localhost:12312`。

停止并删除：

```bash
docker rm -f profile-web
```

### 方式 B：Compose 两容器（任务五）

```bash
docker compose up -d --build
docker compose ps
```

浏览器打开 `http://localhost:12312`。

> 如果之前运行过单容器，先执行 `docker rm -f profile-web`，否则 `12312` 会被占用。

查看日志、停止：

```bash
docker compose logs -f proxy
docker compose down
```

## 二、Dockerfile 逐行说明

```dockerfile
FROM nginx:1.27.5-alpine
LABEL org.opencontainers.image.title="profile-homepage" \
      org.opencontainers.image.description="A static personal homepage served by Nginx"
ENV APP_ENV=production
COPY index.html /usr/share/nginx/html/index.html
EXPOSE 80
HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
  CMD wget -q -O /dev/null http://127.0.0.1/ || exit 1
CMD ["nginx", "-g", "daemon off;"]
```

| 指令 | 作用 |
|---|---|
| `FROM nginx:1.27.5-alpine` | 以固定补丁版本的 Alpine Nginx 为基础镜像 |
| `LABEL` | 给镜像加标题、描述等元数据，方便识别 |
| `ENV APP_ENV=production` | 设置镜像内默认环境变量；静态页面本身不读取它，但演示了运行时配置方式 |
| `COPY index.html /usr/share/nginx/html/index.html` | 把宿主机页面复制到 Nginx 默认站点目录 |
| `EXPOSE 80` | 声明容器内服务监听 80 端口，属于文档/元数据，不会自动发布到宿主机 |
| `HEALTHCHECK` | 访问容器内首页判断是否健康；Dockerfile 默认每 30 秒一次，`compose.yaml` 为演示缩短为 5 秒 |
| `CMD ["nginx", "-g", "daemon off;"]` | 前台运行 Nginx，保证容器主进程不退出 |

### 1. 为什么选 Nginx？页面放哪个目录？

这是一个纯静态页面，不需要后端语言运行时。Nginx 体积小、启动快、静态文件服务稳定，官方镜像维护也成熟。Nginx 默认站点目录是：

```text
/usr/share/nginx/html
```

所以把 `index.html` 复制到 `/usr/share/nginx/html/index.html`，访问容器 80 端口就能看到页面。

### 2. `EXPOSE` 和运行时 `-p` 的区别

- `EXPOSE 80` 只是声明“这个镜像里的服务打算监听 80”，是给使用者和工具看的元数据；它不会在宿主机上打开端口。
- `docker run -p 12312:80` 才会做端口发布：宿主机 `12312` 的流量转发到容器 `80`。
- 只在 Dockerfile 里写 `EXPOSE`、运行时不用 `-p`，宿主机浏览器访问不到。

### 3. 修改页面后为什么要重新构建？

镜像构建时，`COPY` 已经把 `index.html` 写进镜像层。容器启动时使用的是镜像里的那份文件，不会自动读取宿主机上后来修改的版本。只 `docker restart` 同一个容器，仍然使用旧镜像层，所以页面不会变。

需要：

```bash
docker build -t profile-web:1.0.0 .
docker rm -f profile-web
docker run -d --name profile-web -p 12312:80 profile-web:1.0.0
```

如果只是开发阶段想避免反复构建，可以用 bind mount 把宿主机目录挂进容器：

```bash
docker run -d --name profile-web-dev \
  -p 12312:80 \
  -v "$PWD/index.html:/usr/share/nginx/html/index.html:ro" \
  profile-web:1.0.0
```

但作业要求“修改页面后重新构建”，正式提交仍应展示重建流程。

### 4. `ENV` 是什么？

`ENV` 用来在镜像里设置环境变量，例如：

```dockerfile
ENV APP_ENV=production
```

运行时可以覆盖：

```bash
docker run -e APP_ENV=staging -p 12312:80 profile-web:1.0.0
```

需要设置环境变量的典型场景：区分开发/生产环境、配置外部 API 地址、开关功能、指定日志级别等。密码、Token 这类敏感信息不建议直接写进 `ENV`，应使用 Docker secrets 或外部配置。

## 三、镜像仓库、命名空间和版本

本项目使用：

```text
nginx:1.27.5-alpine
```

对应完整引用可以写成：

```text
docker.io/library/nginx:1.27.5-alpine
```

拉取到的镜像 digest：

```text
sha256:65645c7bb6a0661892a8b03b89d0743208a18dd2f3f17a54ef4b76fb8e2f2a10
```

### 1. `1.27-alpine` 和 `latest` 的区别

- `latest` 是浮动标签，会随时间指向不同版本，今天构建和明天构建可能不是同一个镜像，不利于复现。
- `1.27-alpine` 固定了主次版本，但仍可能随补丁更新而移动。
- 本项目进一步固定到 `1.27.5-alpine`，并记录 digest；需要完全可复现时，可以直接用 digest 引用。

### 2. `alpine`、`slim`、`bookworm` 是什么

- `alpine`：基于 Alpine Linux，体积小，使用 musl libc 和 BusyBox；适合简单静态服务。
- `slim`：基于 Debian 的精简变体，去掉部分文档和工具，体积比完整 Debian 小，但兼容性与 Debian 一致。
- `bookworm`：Debian 12 的代号，表示完整的 Debian 基础系统，软件包兼容性好，但体积更大。

选择 `alpine` 的原因是：本作业只提供静态文件，不需要 glibc 或复杂系统工具，镜像越小越好。

### 3. `library/nginx` 和 `bitnami/nginx` 的区别

- `library/nginx` 是 Docker 官方镜像命名空间，由 Docker 维护，更新和文档比较标准，默认以 root 启动 master 进程，配置路径就是常见的 `/etc/nginx`、`/usr/share/nginx/html`。
- `bitnami/nginx` 是 Bitnami 维护的第三方镜像，通常做了非 root、安全加固和不同的目录约定，适合直接上生产；但配置路径、用户权限和挂载方式与官方镜像不同，初学阶段更容易踩权限坑。

本作业是静态页面部署练习，选官方 `library/nginx` 更直接，资料也最多。

## 四、Compose 两容器说明

`compose.yaml` 定义了 `web` 和 `proxy` 两个服务：

- `web`：用本项目 Dockerfile 构建，容器内监听 80，不发布到宿主机。
- `proxy`：官方 Nginx，发布宿主机 `12312:80`，把请求转发到 `web:80`。

### 1. Compose 是什么？比手动起容器方便在哪

Compose 是用 YAML 描述多容器应用的工具。它把镜像、端口、挂载、网络、依赖关系写在一个文件里，一条 `docker compose up -d` 就能按顺序创建网络和容器。

相比手动 `docker run`，好处是：

- 配置可版本化，换一台机器也能复现；
- 自动创建专用网络，服务名直接互相访问；
- 一条命令启停整组容器；
- 服务依赖、健康检查、重启策略都能声明。

### 2. 哪个服务发布端口？

只有 `proxy` 需要发布宿主机端口：

```yaml
ports:
  - "12312:80"
```

`web` 只需要在 Compose 网络内被 proxy 访问，所以写 `expose: ["80"]` 即可。`expose` 同样只是声明，不发布到宿主机；它让配置意图更清楚。

### 3. proxy 怎么找到 web？为什么 web 不用发布端口？

proxy 的配置里写的是：

```nginx
proxy_pass http://web:80;
```

Compose 会为项目创建默认网络，并把服务名 `web`、`proxy` 注册为网络别名。Docker 内置 DNS 会把 `web` 解析成 web 容器的内部 IP，所以 proxy 可以直接访问 `web:80`。

web 不需要发布端口，因为 proxy 和 web 在同一个 Compose 网络里，直接用容器 IP 通信；只有需要从宿主机浏览器访问的服务才需要 `ports`。

### 4. 默认网络和服务名解析

Compose 默认创建一个 bridge 网络，名字通常是：

```text
<项目名>_default
```

本项目是：

```text
profile-site_default
```

容器内的 DNS 解析由 Docker 的嵌入式 DNS 服务（通常是 `127.0.0.11`）处理，服务名就是 DNS 名。也可以给服务配置 `aliases`，但默认服务名已经够用。

### 5. `depends_on` 能保证 web 准备好吗？

普通的：

```yaml
depends_on:
  - web
```

只保证启动顺序，不保证 web 已经能接收请求。

本项目用了健康检查条件：

```yaml
depends_on:
  web:
    condition: service_healthy
```

web 的 healthcheck 通过后，proxy 才会启动。即便如此，应用层仍建议做重试和超时处理，因为容器“健康”不等于某一个具体请求一定成功。

## 五、验证命令

```bash
# 单容器或 Compose，二者使用同一个地址，启动其中一个即可
curl -I http://localhost:12312

# 查看服务状态
docker compose ps

# 查看 proxy 日志
docker compose logs proxy

# 进入 web 容器检查文件
docker compose exec web ls -l /usr/share/nginx/html
```

本机验证结果：

- 单容器 `http://localhost:12312` 返回 `200`
- Compose 代理 `http://localhost:12312` 返回 `200`（与单容器二选一运行）
- `web` 容器状态为 `healthy`
- `proxy` 能通过 `web:80` 取到页面

## 六、GitHub 提交

本地仓库已完成 4 次提交：

```text
feat: add personal homepage
build: add Dockerfile and Nginx proxy
docs: add Compose setup and deployment notes
fix: update grade to 2026
```

公开仓库地址：

```text
https://github.com/M3G4prince/git
```

如果克隆到新机器，执行：

```bash
git clone https://github.com/M3G4prince/git.git
cd git
docker compose up -d --build
```

本地已有仓库时：

```bash
git remote add origin https://github.com/M3G4prince/git.git
git branch -M main
git push -u origin main
```

## 七、环境

- Windows 11
- Docker Desktop 4.102.0
- Docker Engine 29.10.1
- Docker Compose v5.8.1
- 基础镜像：`nginx:1.27.5-alpine`
