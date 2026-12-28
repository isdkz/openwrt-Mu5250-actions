# openwrt-Mu5250-actions

用于云端编译 **[Jack-bin183/openwrt-Mu5250](https://github.com/Jack-bin183/openwrt-Mu5250)**（中兴 U60 Pro / MU5250 的 OpenWrt 25.12.6 移植工程）的 GitHub Actions 工作流仓库。

仓库本身不存放源码，每次构建时通过 `actions/checkout` 拉取上游仓库，调用其自带的 `scripts/build-from-source.sh` 完成全量源码编译，并上传安装包与一键安装脚本。

## 目录结构

```
.
├── .github/workflows/build.yml   # 唯一的构建工作流
├── README.md
└── .gitignore
```

## 使用方法

### 1. 推送到 GitHub

在 GitHub 上新建一个空仓库（例如 `openwrt-Mu5250-actions`，不要勾选初始化 README），然后在本目录执行：

```bash
git remote add origin https://github.com/<你的用户名>/openwrt-Mu5250-actions.git
git push -u origin main
```

### 2. 手动触发构建

打开仓库的 **Actions → Build U60 Pro OpenWrt → Run workflow**，按需填写：

| 参数 | 默认值 | 说明 |
| --- | --- | --- |
| `upstream_ref` | `main` | 上游 `openwrt-Mu5250` 的分支 / 标签 / 提交 SHA |
| `openwrt_tag` | `v25.12.6` | OpenWrt 基础源码标签（传给脚本的 `OPENWRT_TAG`），必须是 `openwrt/openwrt` 中真实存在的标签，留空即用默认值；工作流会先用 `git ls-remote` 校验，写错会立即报错并列出可用标签 |
| `release_tag` | 留空 | 填了则构建成功后同时发布为 GitHub Release（如 `v1.0.0`）；留空仅上传 Artifact |

构建完成后，在本次运行的 **Artifacts** 区域下载 `u60pro-openwrt-build-<运行编号>`，内含：

- `u60pro-openwrt-25.12.6-universal.tar.gz`：通用脱敏系统与引导归档包
- `u60pro-openwrt-25.12.6-universal.tar.gz.sha256`：SHA256 校验文件
- `u60-install.sh`：WebSSH 一键安装 / 保留配置升级 / 无损卸载脚本

### 3. 打标签自动发布 Release

```bash
git tag v1.0.0
git push origin v1.0.0
```

推送 `v*` 标签后会自动构建，并在成功后创建同名 Release 并上传上述三个文件。若 Release 已存在，则覆盖上传附件。

## 工作流说明

1. **释放磁盘**：使用 `jlumbroso/free-disk-space@v2` 清理 runner 上预装的 Android / .NET / GHC、Go / Node / Ruby 运行时缓存、大型软件包与 Docker 镜像，腾出约 30 GB 空间（上游文档建议预留 35 GB）。
2. **校验标签**：用 `git ls-remote` 检查 `openwrt_tag` 在 `openwrt/openwrt` 中是否存在，无效标签在安装依赖前就快速失败并列出可用的 `v25.12.x` 标签。
3. **安装依赖**：安装与上游 README 一致的 Ubuntu 编译依赖（`build-essential`、`clang`、`flex`、`bison`、`gcc-multilib`、`libncurses-dev`、`libssl-dev`、`python3-pyelftools`、`swig` 等）。
4. **缓存下载**：缓存 OpenWrt `dl/` 与 FreeType / lpac 等源码包，重复构建时跳过大部分下载。
5. **全量编译**：执行上游 `scripts/build-from-source.sh`：编译 OpenWrt toolchain 与 rootfs → 交叉编译 FreeType 2.13.3 → 编译全部自定义 C 守护进程与小屏 UI → 打包 `dist/`。
6. **校验与上传**：执行 `sha256sum -c` 校验安装包，上传 Artifact，并在标签触发或指定 `release_tag` 时发布 Release。

## 注意事项

- **`openwrt_tag` 不要手填错**：默认 `v25.12.6` 与上游 `configs/u60-b31-stage5.config` 配套；`openwrt/openwrt` 现有 `v25.12.0` ~ `v25.12.7`，不要在版本号后自行加后缀（如 `v25.12.6_00` 不存在）。参数填错后请重新点 **Run workflow**，**不要**用 `Re-run failed jobs`（会沿用旧的错误输入）。
- **耗时**：GitHub 免费托管 runner 为 4 核 / 16 GB 内存，首次全量编译（含 OpenWrt 工具链）通常需要 **约 1.5–3 小时**，工作流超时设为 350 分钟（低于 6 小时硬上限）。若上游配置或缓存导致超时，可在组织/账号支持的前提下改用更大规格的 runner，并修改 `runs-on`。
- **磁盘**：完整编译接近免费 runner 的磁盘余量上限。工作流在构建前会检查可用空间并给出警告；如遇到 `No space left on device`，可考虑删除 `Cache OpenWrt download archives` 步骤后重试，或使用更大规格的 runner。
- **网络**：构建过程需要访问 GitHub、`git.openwrt.org`、`downloads.openwrt.org`、Savannah / SourceForge 等站点，偶发拉取失败时直接在 Actions 页面 **Re-run failed jobs** 即可（`dl/` 缓存会保留已下载的源码包）。
- **权限**：`permissions: contents: write` 仅用于发布 Release；Fork 仓库运行工作流时如遇 `Resource not accessible by integration`，请在仓库 **Settings → Actions → General → Workflow permissions** 中确认允许读写。
- **合规**：本项目仅为上游开源工程的自动化编译封装，产物与上游一致，仅供学习研究使用，请遵守所在地法律法规；固件刷写与使用风险由使用者自行承担。

## 上游项目

- 源码仓库：<https://github.com/Jack-bin183/openwrt-Mu5250>
- 许可证：GPL-3.0-or-later
