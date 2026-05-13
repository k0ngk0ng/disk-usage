# Disk Usage

一个原生 macOS SwiftUI 小工具，用来分析目录磁盘占用，并用热力图展示空间热点。

## 功能

- 选择任意目录扫描空间占用
- 扫描时显示统计和计算进度
- 热力图按面积展示文件和文件夹大小
- 点击文件夹块进入下一级，面包屑返回上层
- 右键热力图块或列表项，可在 Finder 中显示或移到废纸篓
- 扫描结果保存到历史记录；再次打开同一目录会优先读取缓存
- 目录可能变化时会提示，可手动重新扫描

## 构建

```bash
swift build
```

打包成 `.app`：

```bash
./scripts/build_app.sh
```

生成的应用在：

```text
build/Disk Usage.app
```

打包成 `.dmg`：

```bash
./scripts/package_dmg.sh
```

生成的镜像在：

```text
build/DiskUsage-<version>.dmg
```
