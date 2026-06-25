# kana-ai-video-factory

卡纳AI&软装课程宣传视频模板项目，用于生成暗黑科技风、绿色光效、真人口播、录屏演示、课程案例展示和动态字幕的视频。

## 一键渲染

```powershell
npm run render
```

输出文件：

```text
output/final-16x9.mp4
output/final-9x16.mp4
```

渲染固定使用 CPU 编码：

```text
libx264 + aac + yuv420p
```

## 素材路径

把正式素材放到这些位置：

```text
public/assets/logo/logo.png
public/assets/talking-head/talking.mp4
public/assets/screen-recording/screen.mp4
public/assets/images/
public/assets/music/bgm.mp3
public/assets/audio/voice.mp3
```

如果素材暂时缺失，渲染器会保留正式版的“待导入素材”区域，方便先检查版式。

## 配置入口

统一编辑：

```text
config.json
```

可配置内容包括标题、副标题、CTA、素材路径、字幕脚本、横版/竖版尺寸、输出文件名和编码参数。

字幕文案来源：

```text
scripts/video-script.md
```

每一行正文会自动切成一段字幕；标题行会被忽略。

## 本地预览

```powershell
npm run serve
```

访问：

```text
http://localhost:4173
```

## 环境检查

```powershell
npm run check
```

当前机器已检测到：

```text
Node.js v24.18.0
npm 11.16.0
FFmpeg 8.1.1
```
