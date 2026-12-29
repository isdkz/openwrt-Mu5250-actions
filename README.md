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
| `openwrt_tag` | `v25.12.6` | OpenWrt 基础源码标签（传给脚本的 `OPENWRT_TAG`） |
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

### 4. 每天定时检查上游更新（有新提交才编译）

工作流内置了定时任务，**每天北京时间 03:17**（UTC 19:17，cron `17 19 * * *`）自动执行：

1. `check` 任务查询上游 `Jack-bin183/openwrt-Mu5250` 的 `main` 最新提交 SHA；
2. 检查本仓库是否已存在名为 `u60-<提交短哈希>`（取 SHA 前 9 位，如 `u60-b0999db8d`）的标签/Release；
3. 已存在 → 判定为"已构建过"，几秒内结束，不编译；
4. 不存在 → 编译该提交，成功后自动创建 `u60-<短哈希>` 的 Release（附带三个产物，Release 正文写明上游提交链接），该标签即作为"已构建"记录；若编译失败则不创建标签，次日自动重试。

说明：

- 定时任务只跑在默认分支 `main` 上；手动 `Run workflow` 和推送 `v*` 标签仍保持无条件构建，不受"已构建"记录限制。
- 定时触发的 `release_tag` 入参为空，Release 标签固定为 `u60-<短哈希>`；手动触发填 `release_tag`、或推送 `v*` 标签的规则不变。
- Release 中的产物永久保留（Artifact 只保留 60 天），所以每天的新提交构建结果都会留档在 Releases 页面。

## 工作流说明

1. **定时检查（仅 schedule 触发）**：`check` 任务用 `gh api` 取上游 `main` 最新提交并比对 `u60-<短哈希>` 标签，决定是否继续编译；无新提交时整个工作流几秒结束。
2. **释放磁盘**：使用 `jlumbroso/free-disk-space@v2` 清理 runner 上预装的 Android / .NET / GHC、Go / Node / Ruby 运行时缓存、大型软件包与 Docker 镜像，腾出约 30 GB 空间（上游文档建议预留 35 GB）。
3. **安装依赖**：安装与上游 README 一致的 Ubuntu 编译依赖（`build-essential`、`clang`、`flex`、`bison`、`gcc-multilib`、`libncurses-dev`、`libssl-dev`、`python3-pyelftools`、`swig` 等）。
4. **预克隆源码树并缓存下载**：先按 `OPENWRT_TAG` 浅克隆 OpenWrt 源码到 `build/work/openwrt`，再解压 `dl/` 与 FreeType / lpac 等缓存（顺序不能反：若缓存先解压出非空的 `build/work/openwrt` 目录，上游脚本的 `git clone` 会因目标目录非空而失败）。
5. **全量编译**：执行上游 `scripts/build-from-source.sh`：编译 OpenWrt toolchain 与 rootfs → 交叉编译 FreeType 2.13.3 → 编译全部自定义 C 守护进程与小屏 UI → 打包 `dist/`。
6. **校验与上传**：执行 `sha256sum -c` 校验安装包，上传 Artifact，并在标签触发、指定 `release_tag`、或定时构建时发布 Release（定时构建的 Release 标签为 `u60-<上游短哈希>`）。

## 注意事项

- **定时任务注意**：GitHub 的 `schedule` 使用 UTC 且可能有几分钟到几十分钟延迟；仓库 60 天无任何提交/交互时，定时工作流会被 GitHub 自动停用，需要在 Actions 页面点 **Enable workflow** 重新启用。定时构建失败时 GitHub 会按账号通知设置发邮件提醒。
- **额度**：公开仓库的标准 runner 免费且不限时长；私有仓库免费额度为 2000 分钟/月，上游每天有新提交时每天约 1.5 小时的编译会超出免费额度，建议公开仓库或降低检查频率（如改为每周 `17 19 * * 0`）。
- **耗时**：GitHub 免费托管 runner 为 4 核 / 16 GB 内存，首次全量编译（含 OpenWrt 工具链）通常需要 **约 1.5–3 小时**，工作流超时设为 350 分钟（低于 6 小时硬上限）。若上游配置或缓存导致超时，可在组织/账号支持的前提下改用更大规格的 runner，并修改 `runs-on`。
- **磁盘**：完整编译接近免费 runner 的磁盘余量上限。工作流在构建前会检查可用空间并给出警告；如遇到 `No space left on device`，可考虑删除 `Cache OpenWrt download archives` 步骤后重试，或使用更大规格的 runner。
- **网络**：构建过程需要访问 GitHub、`git.openwrt.org`、`downloads.openwrt.org`、Savannah / SourceForge 等站点，偶发拉取失败时直接在 Actions 页面 **Re-run failed jobs** 即可（`dl/` 缓存会保留已下载的源码包）。
- **权限**：`permissions: contents: write` 仅用于发布 Release；Fork 仓库运行工作流时如遇 `Resource not accessible by integration`，请在仓库 **Settings → Actions → General → Workflow permissions** 中确认允许读写。
- **合规**：本项目仅为上游开源工程的自动化编译封装，产物与上游一致，仅供学习研究使用，请遵守所在地法律法规；固件刷写与使用风险由使用者自行承担。

## 上游项目

- 源码仓库：<https://github.com/Jack-bin183/openwrt-Mu5250>
- 许可证：GPL-3.0-or-later
