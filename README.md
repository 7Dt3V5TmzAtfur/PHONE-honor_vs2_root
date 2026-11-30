# HONOR Magic Vs2 (VER-AN00) 临时 Root + 系统加固

> **一台锁 BL 的荣耀折叠屏，如何在不刷机、不解锁的前提下拿到临时 root，
> 并彻底关掉系统更新、安装检查提示、广告与云监控。**
>
> 全部文件已打包，**不需要重新下载 7-8 GB 的 OTA 全量包**。

---

## 目标设备（本方案实测环境）

| 项 | 值 |
|---|---|
| 机型 | HONOR Magic Vs2（**VER-AN00** / 固件家族 **VES-AN00**） |
| SoC | Snapdragon 8 Gen 2（SM8550 / taro） |
| 系统 | **MagicOS 9.0.0.187**（`9.0.0.187CHNC00E187R5P15`，Android 15） |
| 安全补丁 | 2025-08-01 |
| **内核** | **`5.10.226-android12-9-gd118e0c61d77`** |
| Bootloader | **锁定**（verified boot green，荣耀官方无解锁途径） |

> 内核版本必须**逐字符一致**才能直接用本仓库的预编译 exploit。
> 其他版本见 [docs/02 §4 适配指南](docs/02-原理与攻击链解析.md#四如果要适配新内核)。

---

## 成果

| 项目 | 状态 | 证据 |
|---|---|---|
| **临时 Root** | ✅ **成功** | `/proc/modules`：`kernelsu 212992 1 - Live (OE)` |
| Root 形态 | ✅ KernelSU **越狱模式（LKM late-load）** | 管理器显示「工作中 [越狱模式]」 |
| **ADB Root** | ✅ 已启用 | `adb shell id` → `uid=0 context=u:r:ksu:s0` |
| **OTA 检测/提示** | ✅ **已封堵** | 四包 DISABLED + 缓存清空 + `update_engine` stopped |
| **安装检查提示** | ⚠️ **已大幅削弱** | 扫描进程被周期性 kill（系统签名保护无法彻底禁用） |
| **广告/云监控** | ✅ **已拦截** | 56 条 iptables DROP，实测 `rc=1` 阻断 |

---

## ⚡ 最快路径：一键包（推荐）

**不想看文档？直接用这个：**

```
oneclick/OneClickRoot-v1.0.zip   (22.8 MB)
```

1. 解压 → 手机开 USB 调试 → 插线 → 手机点「允许」
2. **双击 `一键Root.exe`**
3. 等 3-5 分钟 → 看到 `DONE` 完成

exe 自动做 7 件事：校验内核 → 拿 root（失败重试3次）→ 部署广告拦截 → 系统加固。

**前置依赖**：`adb`（SDK platform-tools）+ `Git for Windows`（提供 bash 跑 setup.sh）

详细说明见 [oneclick/一键包说明.md](oneclick/一键包说明.md) · exe 源码 [oneclick/src/Vs2Root.cs](oneclick/src/Vs2Root.cs)

---

## 一、这个方案怎么工作（30 秒理解）

```
BL 锁定（不能刷 boot.img）
   ↓
利用内核漏洞 CVE-2026-43499（5.10 分支 EOL，永不回修）
   ↓
GhostLock 框架：KASLR 泄漏 → futex UAF → 内核任意写
   ↓
SELinux permissive + sig_enforce 清零
   ↓
加载未签名的 kernelsu.ko  →  拿到 uid=0
   ↓
用 root 做系统加固（OTA/广告/扫描）→ 重启后自动恢复原状
```

**关键优势**：**不修改任何分区**（模块是内存加载），所以：
- **不可能变砖**
- **重启即恢复原厂状态**
- 无需 fastboot / recovery / Magisk 补丁

**代价**：重启后 root 消失，需重新执行一次（约 3 分钟）。

---

## 二、快速开始（3 步）

### 步骤 1：确认内核匹配

```bash
adb shell uname -r
# 必须输出：5.10.226-android12-9-gd118e0c61d77
```

### 步骤 2：跑 GhostLock

```bash
tar xzf files/ghostlock-v0.3.2-H80GT.tar.gz
cd ghostlock
sh setup.sh <你的adb序列号>     # 提示 untested 时输入 y
```

等约 3 分钟，看到：
```
=== final ===
KernelSU module loaded
```

### 步骤 3：装正确的管理器 + 开启 ADB Root

```bash
adb install -r /path/to/files/KernelSU_v3.3.0_32601-release.apk
```

⚠️ **必须是 v3.3.0**（`files/` 里已含）。v3.3.1 在荣耀折叠屏上有 UI bug——**底部/侧边导航栏不渲染**，无法点"超级用户"。

打开 KernelSU →
1. 确认顶部显示 **「工作中 [越狱模式]」+ 绿色对勾**
2. **设置 → 打开「ADB Root」**
3. **超级用户 → 把 Shell 的开关打开**

验证：
```bash
adb root
adb shell id
# uid=0(root) ... context=u:r:ksu:s0
```

> ⚠️ **不要点管理器里的「发现新版本，点击升级！」** —— 升到 v3.3.1 就失去导航栏。

---

## 三、系统加固（三项目标）

详细步骤 + 全部实测数据见 **[docs/05-系统加固与反监控.md](docs/05-系统加固与反监控.md)**。

### 一键执行

```bash
adb push tools/harden.sh /data/local/tmp/
adb shell 'sh /data/local/tmp/harden.sh'
```

### 做了什么

| # | 动作 | 效果 |
|---|---|---|
| 1 | 禁用 OTA 四包（`ouc` / `upgradeguide` / `systemappsupdater` / `hnstartupguide`） | 设置里的「软件更新」入口失效，不再检查/提示/下载 |
| 2 | 清空 `/data/update/HnOUC/*` | 删除已下载的 7.78 GB 全量包 |
| 3 | 禁用 `securityserver` / `securitypluginbase` / `UEInfoCheck` | 削弱安装扫描与遥测上报 |
| 4 | 安装 `adblock_honor` KSU 模块 | 56 条 iptables DROP 拦截广告/监控域名（开机自动重建） |
| 5 | **禁用荣耀云监控 `com.hihonor.ddmp` + `com.hihonor.collect`**（2026-12-01） | 切断 HnDRSP 埋点管道与 HiAnalytics 采集（该组件持有录屏/录音/读帧缓冲越权权限）。详见 [docs/05 §三之五](docs/05-系统加固与反监控.md) |
| 6 | **禁用高通 QDMA `com.qti.qcc` + Google 广告框架**（2026-12-01，UAD 比对发现） | 高通设备管理分析平台（212× `qdma`）与 `adservices.api` / `ondevicepersonalization`。详见 [docs/05 §三之六](docs/05-系统加固与反监控.md) |

> **累计禁用包数：194 个**（2026-12-01 核对）

> **`com.qti.qcc` 特殊说明**：manifest 声明 `android:persistent="true"`，
> `pm disable-user` / `pm suspend` / `kill -9` 都无法阻止系统重拉（`*PERS*` 标记）。
> 但实测 `enabled=3` 后它**零文件、零网络、零采集**，只剩一个 ~80MB 的空进程壳。
> 彻底移除需解锁 BL 改 vendor 分区，本机做不到。

### 广告拦截覆盖

57 个域名 → 56 个 IP，包含：字节系（`ad.zijieapi.com` / `applog.snssdk.com` / `aweme.snssdk.com`）、
腾讯系（`bugtrace.3g.qq.com`）、阿里系（`applog.uc.cn`）、友盟、火山引擎、Sigmob、小米推送等。

**实测验证**：
```
117.92.245.190 (ad.zijieapi.com)   → rc=1  阻断 ✅
182.243.27.220 (applog.snssdk.com) → rc=1  阻断 ✅
223.5.5.5      (对照组)            → rc=0  通畅 ✅
```

完整清单：[`files/adblock_honor_module/adblock_honor/bl.txt`](files/adblock_honor_module/adblock_honor/bl.txt)

---

## 四、仓库结构

```
honor-vs2-root/
├── README.md                          ← 本文件
├── docs/
│   ├── 01-越狱操作步骤.md              ← 逐步教程（PC / 手机两种模式）
│   ├── 02-原理与攻击链解析.md           ← CVE 原理 + GhostLock 全阶段 + 适配新内核指南
│   ├── 03-文件说明与校验.md             ← 每个文件的用途、来源、SHA256
│   ├── 04-故障排查.md                  ← 已知失败模式 + OTA 包获取方法
│   ├── 05-系统加固与反监控.md           ← **三项目标的完整实现与验证**
│   ├── 06-重启后恢复状态.md             ← **⭐ 重启后照这份恢复（含完整基线快照）**
│   ├── 07-已卸载应用清单.md             ← 删了哪些/如何装回来/不要删什么
│   └── sha256.txt
├── files/
│   ├── ghostlock-v0.3.2-H80GT.tar.gz         ← GhostLock 原始发布包（22.8 MB，含 18 个固件版本）
│   ├── exploit-9.0.0.187-patched              ← 本机专用 exploit（已修 rt_sched_class 常量）
│   ├── kernelsu.ko / ksud / load_ko /
│   │   magiskpolicy / kmsg_dumper /
│   │   ksu_rules / ksu_loader.tmpl / manifest ← 运行时文件（解包后同目录）
│   ├── KernelSU_v3.3.0_32601-release.apk      ← **唯一 UI 正常的管理器**（10.8 MB）
│   ├── KernelSU_Next_v3.4.2.apk               ← 备选管理器（未验证）
│   └── adblock_honor_module/                  ← 广告拦截 KSU 模块（可直接部署）
│       └── adblock_honor/
│           ├── module.prop
│           ├── post-fs-data.sh                ← 开机重建 iptables 规则
│           ├── service.sh                     ← 开机启动 scan killer
│           ├── kscan_kill.sh                  ← 每 5 秒杀 security_scan
│           ├── bl.txt                         ← 57 个域名清单
│           ├── ips.txt                        ← 56 个解析 IP
│           └── system/etc/hosts               ← hosts 双保险
├── tools/
│   ├── setup.sh                   ← GhostLock 驱动（已修 Windows 路径 + 自动确认）
│   ├── harden.sh                  ← **一键加固脚本**
│   ├── resolver.sh                ← 域名→IP 解析（用于更新 blocklist）
│   ├── apply_rules.sh             ← iptables 规则生成
│   ├── lsprivilege-extract.exe    ← 内核偏移提取 + CVE 验证
│   └── payload-dumper-go.exe      ← OTA 包解包（提取 boot.img）
└── evidence/
    ├── gl.log                     ← 本次成功运行的完整日志（159 行）
    ├── ksu_load.log               ← 模块加载日志（57 行）
    └── screenshots/
        ├── 01-ksu-jailbreak-mode.png
        └── 02-ksu-about.png
```

---

## 四之补充、KernelSU 模块（可选但推荐）

| 模块 | 文件 | 作用 |
|---|---|---|
| **meta-overlayfs** v1.3.1 | `files/modules/meta-overlayfs.zip` | ⭐ **必装前置**（KSU 3.x 没它模块不挂载） |
| BusyBox NDK v1.36.1 | `files/modules/busybox-ndk.zip` | 358 个 Linux 命令 |
| **adblock_honor** | `files/adblock_honor_module/` | ⭐ **DNS+IP 双层拦截，实测 8/8 阻断 0 误伤** |
| ~~bindhosts v2.1.5~~ | `files/modules/bindhosts.zip` | ❌ **本机无效**（MagicOS netd 不读 hosts），仅存档 |

### 安装顺序（重要）

1. 先装 **meta-overlayfs** → **重启**（唯一需要重启的模块）
2. 再装 BusyBox（可选）
3. 跑 GhostLock 拿 root → `late-load.sh` 自动执行 adblock

### 为什么必须装 meta-overlayfs

> KernelSU v3.0 起移除了内置 overlayfs。**没有 metamodule，所有模块的 `system/` 目录都不会挂载**，只有脚本能跑。

详细说明见 [docs/05 §3.4.5](docs/05-系统加固与反监控.md#345-metamodule-前置kerneluser-3x-硬性要求)。

---

## 五、必需文件清单（复现只需这些）

| 文件 | 大小 | 必需性 | 说明 |
|---|---|---|---|
| `files/ghostlock-v0.3.2-H80GT.tar.gz` | 22.8 MB | **必需** | 含 exploit + 内核模块 + 全部运行文件 |
| `files/KernelSU_v3.3.0_32601-release.apk` | 10.8 MB | **必需** | 管理器（v3.3.1 有 UI bug） |
| `files/adblock_honor_module/` | 7 KB | 可选 | 广告拦截模块（想要拦截才需要） |
| `tools/setup.sh` | 10 KB | 可选 | 已打补丁的驱动脚本（Windows 用户建议用） |
| `tools/harden.sh` | 3 KB | 可选 | 一键加固 |

**总计约 34 MB** —— 对比原 OTA 全量包 7.78 GB，省掉 99.6% 的下载量。

---

## 六、文件校验

```bash
cd honor-vs2_root && sha256sum -c docs/sha256.txt
```

关键文件 SHA256：

```
b4a059ace71de2fa65cc7f12b1c58d55fc23ab25e057ee4230ce779742abe450  KernelSU_v3.3.0_32601-release.apk
07107f577256a7c455bd86f38c55f08c2b91cc07c81e5f64e1aea935569b81e3  ghostlock-v0.3.2-H80GT.tar.gz
8f6492ef03fbc4ed52e6f0db4564c0b69f9bbd71880cc98a74e0b8dd5f77686f  exploit-9.0.0.187-patched
```

---

## 七、为什么是「临时」root

| 限制 | 原因 |
|---|---|
| 重启失效 | `kernelsu.ko` 是**内存加载**（LKM late-load），不写分区 |
| 无法持久化 | Bootloader 锁定 → verified boot 会拒绝任何改过的 boot.img |
| 无法装 Magisk | 需要 patch boot.img + fastboot flash，BL 锁下不可行 |
| 每次要重跑 | 固有限制；一次约 3 分钟 |

**为什么值得**：锁 BL 的设备上，这是**唯一可行**的 root 途径，且完全不损坏设备。

---

## 八、重启后的恢复清单

> 📖 **详细步骤见 [docs/06-重启后恢复状态.md](docs/06-重启后恢复状态.md)**
> —— 含完整状态基线、逐项验证命令、故障排查表。
>
> **一句话**：`sh setup.sh` → 等 3 分钟 → `sh harden.sh` → 完事。

| 项 | 重启后 | 需手动？ |
|---|---|---|
| Root | ❌ 消失 | ✅ **重跑 GhostLock**（3 分钟） |
| OTA 四包禁用 | ✅ 保持 | 否 |
| 安全组件禁用 | ✅ 保持 | 否 |
| 广告拦截 iptables | ❌ 消失（需 root 才能建） | 自动（重跑 GhostLock 后模块的 `post-fs-data.sh` 生效） |
| ADB Root 开关 | ✅ 保持 | 否 |
| 管理器设置 | ✅ 保持 | 否 |

**建议**：重跑 GhostLock 后执行一次 `sh tools/harden.sh` 确保全部到位。

---

## 九、常见问题

### Q: 能不重启就恢复 root 吗？
不能。内核模块卸载后需要重新执行漏洞利用链。

### Q: 会不会影响保修/变砖？
- **不会变砖**：不写任何分区，最坏情况重启即可
- **保修**：理论上不修改系统完整性状态，但 root 期间被荣耀 TEE 检测到可能记录；风险自担

### Q: v3.3.1 为什么不能用？
荣耀折叠屏（1060×2376 外屏 + 2156×2344 内屏）上，v3.3.1 的 NavigationBar **完全不渲染**（UI dump 里连 clickable 容器都没有）。v3.3.0 正常。

### Q: hosts 方案为什么无效？
Android 14+/MagicOS 的 `netd` 默认不读 `/etc/hosts`。改用 iptables DROP 才有效。

### Q: 安装时还会弹检查提示吗？
**会短暂扫描但不会阻塞安装**。系统签名保护使得无法彻底禁用扫描组件，我们用 kill 进程降低频率。详见 [docs/05 §2](docs/05-系统加固与反监控.md#二软件安装器检查与提示--已中和技术受限说明)。

### Q: 能升级系统吗？
不建议。每次升级会：① 重新启用 OTA 包 ② 可能换内核（偏移全变）③ 可能修补漏洞。**锁定当前 9.0.0.187 即可**。

---

## 十、参考与致谢

| 项目 | 说明 |
|---|---|
| [CVE-2026-43499](https://nvd.nist.gov/vuln/detail/cve-2026-43499) | `rtmutex.c` `remove_waiter()` UAF |
| [yakidango-official/GhostLock-H80GT](https://github.com/yakidango-official/GhostLock-H80GT) | **本方案核心**：荣耀 80 GT 移植，覆盖 18 个 5.10 内核 |
| [anVzdGFtb25/GhostLock-Honor90-REA-AN00](https://github.com/anVzdGFtb25/GhostLock-Honor90-REA-AN00) | 同源移植参考 |
| [CamsShaft/IonStack-S22](https://github.com/CamsShaft/IonStack-S22) | 原始 5.10 研究（三星 S22） |
| [tiann/KernelSU](https://github.com/tiann/KernelSU) | 管理器与管理框架 |
| [marin-m/vmlinux-to-elf](https://github.com/marin-m/vmlinux-to-elf) | kallsyms 恢复（适配新内核时用） |
| [LSPosed/LSPrivilege](https://github.com/LSPosed/LSPrivilege) | `lsprivilege-extract` 偏移提取工具 |

---

## 十一、免责声明

本仓库仅供**自有设备的个人研究**。临时 root 会临时降低设备安全等级
（SELinux permissive + 未签名模块加载 + 内核任意写），存在内核 panic、数据损坏、
被厂商检测的风险。**Iptables 误拦可能导致 App 网络异常。**
请自行备份数据并承担全部风险。**禁止用于他人设备或商业刷机服务。**
