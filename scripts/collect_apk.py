#!/usr/bin/env python3
# ================================================================
# collect_apk.py —— 从 OpenWrt 编译输出收集 WiFi 驱动包及其完整依赖闭包
#
# 用法: python3 collect_apk.py <输出目录> <输入目录1> [输入目录2 ...]
#   输入目录为 bin/packages/aarch64_cortex-a53/packages 与
#   bin/targets/airoha/an7581/packages，内含 .apk 包。
#   脚本解析每个 .apk 内 .PKGINFO 的 pkgname/depend 字段，
#   从种子包出发做 BFS 依赖闭包，把相关包复制到输出目录并生成索引。
# ================================================================
import sys, os, re, shutil, tarfile

SEEDS = {
    # Realtek USB 驱动（morrownr，自建包）
    "kmod-rtl8821cu", "kmod-rtl8812au", "kmod-rtl8814au",
    # MediaTek USB 驱动（mt76，主线）
    "kmod-mt7921u", "kmod-mt76x2u",
    # 固件文件
    "kmod-mt7921-firmware", "kmod-mt7922-firmware",
    # WiFi 框架（out-of-tree mac80211/cfg80211）
    "kmod-cfg80211", "kmod-mac80211",
    # USB 底座
    "kmod-usb-core", "kmod-usb-storage", "kmod-usb-storage-uas",
    "kmod-usb-xhci-hcd", "kmod-usb-xhci-mtk", "kmod-usb3", "kmod-usb-common",
    # 用户态工具
    "wpad-openssl", "hostapd-common", "iw", "iwinfo", "wireless-regdb",
}

VERMAGIC_RE = re.compile(r"[0-9a-f]{32}")

def read_pkginfo(path):
    """读取 .apk（APKv2 = 未压缩 tar）里的 .PKGINFO，返回 (pkgname, deps)。"""
    for mode in ("r:", "r:gz"):
        try:
            with tarfile.open(path, mode) as tf:
                for name in (".PKGINFO",):
                    try:
                        f = tf.extractfile(name)
                    except KeyError:
                        f = None
                    if f is None:
                        continue
                    data = f.read().decode("utf-8", "replace")
                    pkgname, deps = None, []
                    for line in data.splitlines():
                        if line.startswith("pkgname ="):
                            pkgname = line.split("=", 1)[1].strip()
                        elif line.startswith("depend =") or line.startswith("depends ="):
                            for d in line.split("=", 1)[1].split():
                                deps.append(d.strip())
                    if pkgname:
                        return pkgname, deps
        except (tarfile.TarError, EOFError, OSError):
            continue
    # 解析失败：退回用文件名猜包名（kmod-rtl8821cu-6.18.60-...apk → kmod-rtl8821cu）
    base = os.path.basename(path)
    m = re.match(r"^(.*?)\d", base)  # 尽量保守
    return None, []

def normalize_dep(dep):
    """depend 项归一化：剥版本约束，跳过 @ 符号和空项。"""
    dep = dep.strip()
    if not dep or dep.startswith("@"):
        return None
    dep = re.split(r"[=<>~( ]", dep)[0]
    return dep or None

def main():
    if len(sys.argv) < 3:
        print(__doc__)
        sys.exit(1)
    out_dir = sys.argv[1]
    in_dirs = sys.argv[2:]

    # 1. 扫描所有包
    pkgs = {}   # pkgname -> path
    for d in in_dirs:
        if not os.path.isdir(d):
            print(f"::warning::输入目录不存在: {d}")
            continue
        for fn in sorted(os.listdir(d)):
            if not fn.endswith(".apk"):
                continue
            p = os.path.join(d, fn)
            name, deps = read_pkginfo(p)
            if not name:
                # 文件名回退解析: pkgname-version.apk → 取 '-' 分隔的版本前
                stem = fn[:-4]
                m = re.match(r"^([a-z0-9+.-]+?)-[0-9]", stem)
                if m:
                    name, deps = m.group(1), []
                    # kmod 包名可能含数字段（mt7921u），仅当形如 <name>-<ver> 且 name 含 '-'
                else:
                    continue
            # 同名包优先取 targets 目录（含内核模块）
            if name not in pkgs or "targets" in d:
                pkgs[name] = (p, deps)

    print(f"共扫描到 {len(pkgs)} 个包")

    # 2. BFS 依赖闭包
    selected, queue = set(), list(SEEDS)
    missing = []
    while queue:
        name = queue.pop(0)
        if name in selected:
            continue
        if name not in pkgs:
            missing.append(name)
            continue
        selected.add(name)
        path, deps = pkgs[name]
        for dep in deps:
            n = normalize_dep(dep)
            if n and n not in selected:
                queue.append(n)
    for m in sorted(set(missing)):
        if not m.startswith("kernel"):
            print(f"  （依赖闭包外，跳过）{m}")

    # 3. 复制
    os.makedirs(out_dir, exist_ok=True)
    lines = []
    for name in sorted(selected):
        path, deps = pkgs[name]
        dst = os.path.join(out_dir, os.path.basename(path))
        shutil.copy2(path, dst)
        lines.append(f"{name}: {os.path.basename(path)}")
    idx = os.path.join(out_dir, "PACKAGES.txt")
    with open(idx, "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")
    total = sum(os.path.getsize(os.path.join(out_dir, f)) for f in os.listdir(out_dir) if f.endswith(".apk"))
    print(f"✅ 已收集 {len(selected)} 个包（{total/1024/1024:.1f} MB）→ {out_dir}")
    print(f"   索引: {idx}")
    for l in lines:
        print("   " + l)

if __name__ == "__main__":
    main()
