# Pixel 4 XL (coral) SukiSU Nova Kernel (4.14.276)

本项目基于 Google 官方 `android-msm-coral-4.14-android13` (Kernel `4.14.276`) 构建，集成 **SukiSU Nova v3.0.0**（UAPI v6，`builtin` 分支 commit `de36302d`），并提供配套的驱动模块加载与 ADSP 唤醒脚本，完整修复刷入自编译内核后的触屏、Wi-Fi 与音频问题。

## 环境信息
- **适配机型**：Google Pixel 4 XL (`coral`)
- **测试底包**：Android 13 (`TP1A.221005.002.B2`)
- **内核版本**：`4.14.276`
- **Root 管理器**：SukiSU Nova v3.0.0

## 仓库目录结构
```text
.
├── kernel_changes/       # 内核源码改动文件及 sukisu_coral.patch 补丁
│   ├── arch/arm64/configs/floral_defconfig
│   ├── drivers/Kconfig
│   ├── drivers/Makefile
│   └── sukisu_coral.patch
└── module/               # 驱动模块配置与开机修复脚本
    ├── module.prop
    └── post-fs-data.sh
```

---

## 一、普通用户：直接下载 Release 刷入

如果你不想自己搭建编译环境，可以直接前往本仓库的 **[Releases](../../releases)** 页面下载编译好的成品文件。

### 准备工作
1. 已解锁 Bootloader，并在手机设置中开启 **USB 调试**。
2. 手机系统底包为 **Android 13 (`TP1A.221005.002.B2`)**，并提前准备好对应底包的原厂 `stock_boot.img` 以备救砖。
3. 在手机上提前安装好 **SukiSU Nova v3.0.0** 管理器 APK。
4. 从 Releases 下载成对的 `new-boot.img` 和 `coral_modules.zip`。

> **注意**：`new-boot.img` 与 `coral_modules.zip` 必须严格成对使用（来自同一次编译），否则驱动模块无法加载。

### 刷入步骤

1. **推送驱动模块包并临时引导新内核**（安全测试，不破坏原厂分区）：
   ```bash
   adb push coral_modules.zip /sdcard/Download/
   adb reboot bootloader
   fastboot boot new-boot.img
   ```

2. **刷入驱动模块**：
   首次进入系统时，**触屏、Wi-Fi、声音暂时不可用属于正常现象**。请使用以下任意一种方式操作手机：
   - **方式 A**：直接插一个 **Type-C OTG 鼠标** 点击屏幕。
   - **方式 B**：电脑连接手机并运行 `scrcpy --no-audio` 进行投屏操作。

   打开 **SukiSU Nova** → 确认主页显示 **工作中（Working）** → 进入 **模块 → 安装** → 选择 `/sdcard/Download/coral_modules.zip` 刷入。

3. **永久写入 `boot` 分区并重启**：
   模块提示安装完成后，不要直接点重启，在电脑终端执行以下命令将新内核写入分区：
   ```bash
   adb reboot bootloader
   fastboot flash boot new-boot.img
   fastboot reboot
   ```
   重启完成后，触屏、Wi-Fi、音频与 Root 权限即可全部正常工作。

### 救砖 / 还原原厂内核
如果出现无法开机或异常，进入 Fastboot 模式刷回原厂 `stock_boot.img` 即可恢复：
```bash
fastboot flash boot stock_boot.img
fastboot reboot
```

---

## 二、驱动与音频修复说明 (`post-fs-data.sh`)

由于开启 `CONFIG_KPROBES=y` 并集成 SukiSU 改变了内核导出符号校验（`CONFIG_MODVERSIONS`），系统原厂 `/vendor/lib/modules/` 下的 `.ko` 驱动无法直接加载，会导致触屏、Wi-Fi 和音频失效。

本仓库 `module/post-fs-data.sh` 通过以下机制在开机阶段自动完成修复：
1. **按序加载**：优先读取 `/vendor/lib/modules/modules.load`，按原厂顺序 `insmod` 本次自编译的 `.ko` 模块。
2. **多轮依赖解析**：由于部分驱动（如音频 `audio-kernel`、触控 `ftm5` 等）存在复杂的相互依赖关系，脚本会循环执行 5 轮 `insmod` 以确保所有 `.ko` 均成功挂载。
3. **手动唤醒 ADSP**：由于模块加载时机晚于系统原生的 `init.sm8150.rc`，脚本在末尾执行 `echo 1 > /sys/kernel/boot_adsp/boot` 手动唤醒高通 ADSP，彻底解决无声问题。

---

## 三、开发者：从源码自行构建

### 1. 拉取 Google 官方内核源码
在 Ubuntu 编译环境中初始化并同步 `coral` Android 13 内核源码：
```bash
mkdir -p ~/pixel4xl-kernel && cd ~/pixel4xl-kernel
repo init -u https://android.googlesource.com/kernel/manifest -b android-msm-coral-4.14-android13
repo sync -c -j$(nproc)
```

### 2. 集成 SukiSU Nova (UAPI v6)
进入 `private/msm-google` 目录，拉取 SukiSU `builtin` 分支并切换到与 SukiSU Nova v3.0.0 匹配的 commit（`de36302d`）：
```bash
cd ~/pixel4xl-kernel/private/msm-google
git clone -b builtin https://github.com/SukiSU-Ultra/SukiSU-Ultra.git KernelSU
cd KernelSU && git checkout de36302d && cd ..
ln -sf ../KernelSU/kernel drivers/kernelsu
```

### 3. 应用本仓库的内核改动补丁
将本仓库 `kernel_changes/sukisu_coral.patch` 应用到 `private/msm-google`（包含 `floral_defconfig` 中的 `CONFIG_KPROBES=y`、`CONFIG_KSU=y` 等必要配置以及 `drivers/Kconfig`、`drivers/Makefile` 挂载）：
```bash
cd ~/pixel4xl-kernel/private/msm-google
git apply /path/to/pixel4xl-4.14-sukisu/kernel_changes/sukisu_coral.patch
```

### 4. 开始编译
回到内核根目录执行构建脚本：
```bash
cd ~/pixel4xl-kernel
BUILD_CONFIG=private/msm-google/build.config.floral build/build.sh
```
编译完成后，内核镜像 `Image.lz4` 和所有驱动模块 `*.ko` 会输出在 `out/android-msm-pixel-4.14/dist/` 目录下。

---

## 四、打包产物（生成 `new-boot.img` 与 `coral_modules.zip`）

### 1. 使用 `magiskboot` 生成 `new-boot.img`
准备对应底包的原厂 `stock_boot.img` 和编译产物 `Image.lz4`：
```bash
mkdir -p ~/repack && cd ~/repack
cp /path/to/stock_boot.img .
cp ~/pixel4xl-kernel/out/android-msm-pixel-4.14/dist/Image.lz4 .

# 解包原厂 boot.img
magiskboot unpack stock_boot.img

# 替换内核镜像并重新打包
mv Image.lz4 kernel
magiskboot repack stock_boot.img new-boot.img
```
生成的 `new-boot.img` 即为可刷入的新内核镜像。

### 2. 打包 `coral_modules.zip` 驱动模块
将本仓库 `module/` 下的脚本与本次编译生成的全部 `.ko` 文件打包为标准模块压缩包：
```bash
mkdir -p ~/coral_mod/vendor/lib/modules
cp /path/to/pixel4xl-4.14-sukisu/module/module.prop ~/coral_mod/
cp /path/to/pixel4xl-4.14-sukisu/module/post-fs-data.sh ~/coral_mod/
cp ~/pixel4xl-kernel/out/android-msm-pixel-4.14/dist/*.ko ~/coral_mod/vendor/lib/modules/

cd ~/coral_mod
chmod 755 post-fs-data.sh
zip -r ~/coral_modules.zip .
```

---

## 免责声明
刷机与修改内核存在一定风险，请在操作前务必备份重要数据并准备好原厂工厂镜像。因使用本项目导致的任何设备变砖、数据丢失或其他问题，需由使用者自行承担。
