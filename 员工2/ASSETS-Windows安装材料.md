# Windows 安装材料清单

把下列原始文件放在同一目录：

```text
F:\work-2026-b\2026-11-30-antigravity-gpt-arm64\
├── Antigravity.tar.gz
├── awesun_16.8.0.34767_arm64.deb
├── chatgpt_arm64.deb
├── code_1.148.0-1795525917_arm64.deb
├── jingpad-mihomo-manager-install.sh
└── node-v22.23.5-linux-arm64.tar.xz
```

`deploy-two-jingpads.ps1` 会按文件名读取这些文件并复制到每台 JingPad。不要改文件名，除非同步修改 PowerShell 脚本。