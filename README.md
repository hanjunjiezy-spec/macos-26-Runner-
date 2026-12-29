# Xiaomi Pad 6S Pro (`sheng`) 12 GB + 150 GiB `unixnu` 双系统构建仓

基于上游 **`UniXNU-sheng v1.1.1`**（macOS 27.3 `26C5035r`、原生 `NativeMetal`、4 层 DPU 9.0、原生 Touch ID、`--ram 12gb`）适配独立 `150 GiB` `unixnu` 分区（`data_gib = 125` GiB），HyperOS 保留在 A 槽与 `userdata`。

## GitHub Actions 云端构建配置（免费公开仓）

1. 在 GitHub 新建一个 **Public（公开）** 仓库并将本目录推送到 `main`。
2. 打开仓库 **Settings → Secrets and variables → Actions**：
   - **Secrets** 新增：
     - `UNIXNU_UNIQUE_CHIP_ID`：设备 16 位十六进制 CPUID（不含 `0x`）
     - `UNIXNU_LAB_PASSWORD`：macOS 初始管理员密码（用户名 `unixnu`）
   - **Variables** 新增：
     - `UNIXNU_ARTIFACT_RECIPIENT`：本机生成的 `age1...` 公钥
3. 进入 **Actions → `sheng macOS 27.3 dual boot (12GB / 150GiB unixnu)` → Run workflow**，`ram` 保持 `12gb`。

## 下载解密与刷入

构建完成后，从仓库 **Releases** 的 Draft Release 下载全部文件到同一目录，执行：

```sh
shasum -a 256 -c SHA256SUMS
age -d -i /Users/jerry/Downloads/macos/keys/age-key.txt -o boot-12gb.img boot-12gb.img.age
age -d -i /Users/jerry/Downloads/macos/keys/age-key.txt -o data.dbr data.dbr.age
age -d -i /Users/jerry/Downloads/macos/keys/age-key.txt -o unixnu-root.json unixnu-root.json.age
cat unixnu-root.img.zst.age.part-* | age -d -i /Users/jerry/Downloads/macos/keys/age-key.txt | zstd -d -o unixnu-root.img
```

确认 `unixnu-root.json` 中 `"target_partition": "unixnu"` 后，平板进 Fastboot：

```sh
fastboot flash unixnu unixnu-root.img
fastboot reboot bootloader
fastboot boot boot-12gb.img
```
