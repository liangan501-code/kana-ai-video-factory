const DURATION = 60;
const sceneTimings = [
  { selector: ".scene-intro", start: 0, end: 8 },
  { selector: ".scene-value", start: 8, end: 18 },
  { selector: ".scene-demo", start: 18, end: 40 },
  { selector: ".scene-cases", start: 40, end: 52 },
  { selector: ".scene-outro", start: 52, end: 60 }
];

const fallbackConfig = {
  brand: {
    title: "卡纳AI&软装课程",
    subtitle: "用AI提升软装方案效率，让设计表达更高级",
    slogan: "AI工具实战 / 软装方案册 / 小红书获客内容",
    ctaTitle: "关注卡纳AI软装课",
    ctaSubtitle: "领取AI软装课程试听与视频脚本模板"
  },
  assets: {
    logo: "assets/logo/logo.png",
    talkingHead: "assets/talking-head/talking.mp4",
    screenRecording: "assets/screen-recording/screen.mp4",
    caseImagesDir: "assets/images"
  }
};

const fallbackScript = [
  "你是不是也想把AI真正用进软装方案工作流？",
  "卡纳AI软装课，把工具演示变成可以落地的设计方法。",
  "从主题概念、材质色彩，到方案册排版，一步步带你做出客户看得懂的表达。",
  "左侧展示真实录屏操作，右侧保留真人讲解，让学习节奏更清楚。",
  "课程案例会展示AI辅助前后的方案效果、页面结构和视觉重点。",
  "你不需要从零摸索提示词，我们会把常用流程拆成可复用模板。",
  "适合软装设计师、家居顾问、设计助理和想做内容获客的个人品牌。",
  "关注卡纳AI软装课，领取试听课和AI软装视频脚本模板。"
];

const $ = (selector) => document.querySelector(selector);
const $$ = (selector) => Array.from(document.querySelectorAll(selector));

let captions = buildCaptionTimeline(fallbackScript);

function publicPath(assetPath) {
  return `./${assetPath.replace(/^\.?\//, "")}`;
}

async function fetchText(path) {
  const response = await fetch(path);
  if (!response.ok) throw new Error(`Cannot load ${path}`);
  return response.text();
}

async function loadConfig() {
  try {
    const response = await fetch("/config.json");
    if (response.ok) return response.json();
  } catch {
    return fallbackConfig;
  }
  return fallbackConfig;
}

async function loadScriptLines() {
  try {
    const text = await fetchText("/scripts/video-script.md");
    const lines = text
      .split(/\r?\n/)
      .map((line) => line.trim())
      .filter((line) => line && !line.startsWith("#"))
      .map((line) => line.replace(/^\s*[-*]\s*/, "").replace(/^\s*\d+[\.\)、]\s*/, ""));
    return lines.length ? lines : fallbackScript;
  } catch {
    return fallbackScript;
  }
}

function buildCaptionTimeline(lines) {
  const segment = DURATION / lines.length;
  return lines.map((text, index) => ({
    start: index * segment,
    end: Math.min(DURATION, (index + 1) * segment),
    text
  }));
}

function applyConfig(config) {
  $("[data-title]").textContent = config.brand.title;
  $("[data-subtitle]").textContent = config.brand.subtitle;
  $("[data-slogan]").textContent = config.brand.slogan;
  $("[data-cta-title]").textContent = config.brand.ctaTitle;
  $("[data-cta-subtitle]").textContent = config.brand.ctaSubtitle;

  $$("[data-logo], [data-logo-end]").forEach((logo) => {
    logo.src = publicPath(config.assets.logo);
    logo.onerror = () => {
      logo.style.display = "none";
    };
  });

  const screen = $("[data-screen]");
  screen.src = publicPath(config.assets.screenRecording);
  screen.onloadeddata = () => {
    $(".screen-placeholder").style.display = "none";
  };
  screen.onerror = () => {
    screen.style.display = "none";
  };

  const talking = $("[data-talking]");
  talking.src = publicPath(config.assets.talkingHead);
  talking.onloadeddata = () => {
    $(".talking-head .avatar").style.display = "none";
  };
  talking.onerror = () => {
    talking.style.display = "none";
  };
}

function buildGsapTimeline() {
  const tl = gsap.timeline({ repeat: 0 });
  gsap.set(".scene", { opacity: 0, scale: 1.012 });
  gsap.set(".scene-intro", { opacity: 1, scale: 1 });

  tl.from(".scene-intro .logo", { y: 38, opacity: 0, scale: 0.86, duration: 0.62, ease: "back.out(1.8)" }, 0.2)
    .from(".scene-intro .eyebrow", { x: -42, opacity: 0, duration: 0.45, ease: "power3.out" }, 0.42)
    .from(".scene-intro h1", { y: 74, opacity: 0, duration: 0.72, ease: "expo.out" }, 0.62)
    .from(".scene-intro .subtitle", { y: 32, opacity: 0, duration: 0.52, ease: "sine.out" }, 1.14)
    .from(".scene-intro .signal-line", { y: 26, opacity: 0, duration: 0.48, ease: "circ.out" }, 1.36);

  addTransition(tl, ".scene-intro", ".scene-value", 7.58, "scan");
  tl.from(".scene-value .eyebrow", { y: 36, opacity: 0, duration: 0.42, ease: "circ.out" }, 8.18)
    .from(".scene-value h2", { x: -60, opacity: 0, duration: 0.72, ease: "expo.out" }, 8.36)
    .from(".scene-value .subtitle", { y: 34, opacity: 0, duration: 0.46, ease: "power2.out" }, 8.92)
    .from(".keyword-panel span", { scale: 0.82, opacity: 0, rotation: -2, stagger: 0.08, duration: 0.42, ease: "back.out(2)" }, 9.18);

  addTransition(tl, ".scene-value", ".scene-demo", 17.58, "glitch");
  tl.from(".screen-card", { y: 64, opacity: 0, scale: 0.96, duration: 0.68, ease: "power4.out" }, 18.08)
    .from(".screen-toolbar span", { scale: 0, opacity: 0, stagger: 0.07, duration: 0.28, ease: "back.out(2.4)" }, 18.34)
    .from(".talking-head", { x: 72, opacity: 0, scale: 0.86, duration: 0.58, ease: "back.out(1.7)" }, 18.72)
    .from(".demo-note", { y: -38, opacity: 0, duration: 0.48, ease: "sine.out" }, 19.1);

  addTransition(tl, ".scene-demo", ".scene-cases", 39.58, "scan");
  tl.from(".scene-cases .eyebrow", { y: 32, opacity: 0, duration: 0.42, ease: "power2.out" }, 40.12)
    .from(".scene-cases h2", { y: 58, opacity: 0, duration: 0.68, ease: "expo.out" }, 40.36)
    .from(".case-grid article", { y: 52, opacity: 0, scale: 0.96, stagger: 0.14, duration: 0.54, ease: "back.out(1.5)" }, 41.08);

  addTransition(tl, ".scene-cases", ".scene-outro", 51.58, "glitch");
  tl.from(".scene-outro .logo", { scale: 0.75, opacity: 0, duration: 0.58, ease: "back.out(2)" }, 52.08)
    .from(".scene-outro .eyebrow", { y: 28, opacity: 0, duration: 0.42, ease: "circ.out" }, 52.32)
    .from(".scene-outro h2", { y: 52, opacity: 0, duration: 0.62, ease: "expo.out" }, 52.58)
    .from(".scene-outro .subtitle", { y: 28, opacity: 0, duration: 0.48, ease: "sine.out" }, 53.22)
    .to(".scene-outro .scene-content", { opacity: 0, y: -22, duration: 0.8, ease: "power2.in" }, 59.05);

  gsap.to(".radar-line", { x: 820, duration: 4, repeat: 14, yoyo: true, ease: "sine.inOut" });
  gsap.to("#timelineFill", { width: "100%", duration: DURATION, ease: "none" });
}

function addTransition(tl, fromScene, toScene, at, mode) {
  const xFrom = mode === "glitch" ? 18 : 0;
  tl.to(fromScene, { opacity: 0, scale: 1.018, x: xFrom, duration: 0.34, ease: "power4.inOut" }, at)
    .set(toScene, { x: mode === "glitch" ? -18 : 0, scale: 1.012 }, at)
    .to(toScene, { opacity: 1, scale: 1, x: 0, duration: 0.42, ease: "power3.out" }, at + 0.16);
}

function updateCaption(second) {
  const active = captions.find((caption) => second >= caption.start && second < caption.end) || captions[captions.length - 1];
  $("#captionText").textContent = active.text;
}

function startClock() {
  const started = performance.now();
  updateCaption(0);
  const tick = () => {
    const second = ((performance.now() - started) / 1000) % DURATION;
    updateCaption(second);
    requestAnimationFrame(tick);
  };
  requestAnimationFrame(tick);
}

const config = await loadConfig();
const lines = await loadScriptLines();
captions = buildCaptionTimeline(lines);
applyConfig(config);

if (window.gsap) {
  buildGsapTimeline();
} else {
  sceneTimings.forEach((scene, index) => {
    $(scene.selector).classList.toggle("is-active", index === 0);
  });
}

startClock();
