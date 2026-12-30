# openwrt-Mu5250-actions

用于云端编译 U60 Pro（MU5250）两个上游项目的 GitHub Actions 工作流仓库：

- **[Jack-bin183/openwrt-Mu5250](https://github.com/Jack-bin183/openwrt-Mu5250)**：OpenWrt 25.12.6 单用户态移植工程 → `.github/workflows/build.yml`
- **[Jack-bin183/Mwrt-Mu5250](https://github.com/Jack-bin183/Mwrt-Mu5250)**：主线 Linux 7.3.9 + OpenWrt 25.12.7 独立固件工程 → `.github/workflows/build-mwrt.yml`

仓库本身不存放源码，每次构建时通过 `actions/checkout` 拉取上游仓库，调用其自带的 `scripts/build-from-source.sh` 完成全量源码编译，并上传安装包与一键安装脚本。

## 目录结构

```
.
├── .github/workflows/build.yml       # openwrt-Mu5250 构建（OpenWrt 25.12.6）
├── .github/workflows/build-mwrt.yml  # Mwrt-Mu5250 构建（主线 Linux 7.3.9 + OpenWrt 25.12.7）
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

## Mwrt-Mu5250（主线 Linux 7.3.9）构建

工作流 `.github/workflows/build-mwrt.yml`，触发方式：

- 手动：**Actions → Build U60 Pro Mwrt 7.3.9 → Run workflow**
- 推送 `mwrt-v*` 标签：自动构建并发布同名 Release（注意**不要**用 `v*`，那是 openwrt 构建的触发前缀）
- 定时：每天北京时间 03:47（UTC 19:47，cron `47 19 * * *`），检查上游 `main` 是否有新提交；以 `mwrt-<提交短哈希>` 标签判定是否已构建过，有新提交才编译并自动发布该标签的 Release

手动触发参数：

| 参数 | 默认值 | 说明 |
| --- | --- | --- |
| `upstream_ref` | `main` | 上游 `Mwrt-Mu5250` 的分支 / 标签 / 提交 SHA |
| `openwrt_tag` | `v25.12.7` | OpenWrt 基础源码标签（传给脚本的 `OPENWRT_TAG`） |
| `release_tag` | 留空 | 填了则构建成功后发布为 GitHub Release；留空仅上传 Artifact |
| `fw_url` | 留空 | 原厂固件归档下载地址；留空使用本仓库 `fw` Release 的 `u60-fw.tar.gz` 资产 |

产物（Artifact 名 `u60pro-mwrt-build-<运行编号>`）：

- `mwrt-u60pro-7.3.9-installer.tar.gz`：双槽刷机安装包（含自编译签名 `mwrt-7.3.9-boot.img`）
- `mwrt-u60pro-7.3.9-installer.tar.gz.sha256`：SHA256 校验文件
- `u60-install.sh`：原厂系统下刷入 / 切槽 / 卸载脚本

### 一次性准备：原厂 WCN7850 固件归档

Mwrt 上游不包含专有无线固件，编译前必须提供从 U60 Pro 原厂系统提取的 `amss20.bin`、`phy_ucode20.elf`、`bdwlan.elf`、`regdb.bin`。本仓库采用**公开 Release 资产**托管（方案 C）：

1. 在原厂系统 WebSSH 中打包（或用 `scripts/extract-stock-firmware.sh root@192.168.0.1` 后自行打包）：

   ```sh
   tar -czf /tmp/u60-fw.tar.gz -C / \
     firmware/image/kiwi/amss20.bin \
     firmware/image/kiwi/phy_ucode20.elf \
     firmware/image/kiwi/bdwlan.elf \
     firmware/image/kiwi/regdb.bin \
     lib/firmware/regulatory.db
   ```

   > 若设备当前正运行 OpenWrt（openwrt-Mu5250 用户态接管），不想切回原厂系统，可直接在 OpenWrt 的 SSH / WebSSH 里执行仓库自带脚本，把原厂只读 modem 分区里的固件文件打成同一个归档：
   >
   > ```sh
   > wget -qO /tmp/u60-fw-pack.sh https://raw.githubusercontent.com/isdkz/openwrt-Mu5250-actions/main/scripts/extract-fw-on-openwrt.sh && sh /tmp/u60-fw-pack.sh
   > ```
   >
   > 脚本会只读挂载 vfat 分区定位 `image/kiwi`，打包到 `/tmp/u60-fw.tar.gz` 并打印大小与 SHA256（不会修改任何分区）。

2. 把 `u60-fw.tar.gz` 下载到本地（`scp root@192.168.0.1:/tmp/u60-fw.tar.gz .`），在本仓库 **Releases → Draft a new release** 创建 tag 为 **`fw`** 的 Release（标题如 `U60 Pro factory firmware archive`），上传 `u60-fw.tar.gz` 并发布。之后每次构建默认从这个资产下载（归档内缺少 `regulatory.db` 时，内核脚本会自动从 kernel.org 下载，不影响构建）。
3. 也可不建 `fw` Release，手动触发时在 `fw_url` 填写任意可直接下载该归档的 URL。

注意：该归档与构建出的安装包都含高通 WCN7850 专有固件/校准文件，放在公开 Release 即对所有人可见；本项目仅按你的决定如此托管，请自行评估合规与分发风险（也意味着别人可以下载你的 Release 直接刷机）。

### 与 openwrt 构建的差异

- OpenWrt 基础版本为 `v25.12.7`；额外需要 `clang / lld / llvm`（主线内核以 `LLVM=1` 编译）以及 **Go ≥ 1.24**（工作流用 `actions/setup-go@v7` 安装，打包 LuCI 测速后端 `better-speedtest` 所需；Ubuntu 24.04 自带 golang-go 仅 1.22，不够）
- AVB_LE 签名私钥 `kernel-7.3.9/keys/vble-qti.key` 就在上游仓库中，无需额外配置签名密钥
- 磁盘要求由 35 GB 提高到 **60 GB**（工作流清理 runner 后约 119 GB 可用，空间警告阈值相应改为 60 GiB）
- 耗时明显更长：OpenWrt 部分约 1.5 小时 + 主线内核与自定义组件约 0.5–1 小时，全程约 **2–2.5 小时**（首次冷缓存可能接近 3 小时），超时仍为 350 分钟
- 缓存键为 `mwrt-dl-<openwrt_tag>-*`，额外缓存 `build/cache/dl`（含 `linux-7.3.9.tar.xz` 等）
- 上游提交非常频繁（一天可达多次），定时任务每天最多编译一次；如遇失败不会创建 `mwrt-<sha9>` 标签，次日自动重试
- 产物含专有固件，按当前配置会随公开 Release/Artifact 对外可见

## 上游项目

- openwrt-Mu5250：<https://github.com/Jack-bin183/openwrt-Mu5250>（GPL-3.0-or-later）
- Mwrt-Mu5250：<https://github.com/Jack-bin183/Mwrt-Mu5250>（GPL-3.0-or-later）
