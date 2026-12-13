<script setup>
// fork-patch: drop-in replacement for vue-letter's <Letter> (same props), imported by Index.vue.
// Renders the email body in a sandboxed iframe so it looks like it does in a mail client:
// the email's own CSS applies and the dashboard's Tailwind/prose styles do not.
// No allow-scripts: nothing inside the frame can run code; allow-same-origin only lets
// the dashboard measure the content height.
import { computed, onBeforeUnmount, ref } from 'vue';
import {
  sanitize,
  allowedCssProperties as defaultAllowedCssProperties,
} from 'lettersanitizer';
import { useMessageContext } from '../../provider.js';

const props = defineProps({
  html: { type: String, default: '' },
  text: { type: String, default: '' },
  className: { type: String, default: '' },
  allowedCssProperties: {
    type: Array,
    default: () => defaultAllowedCssProperties,
  },
});

// Index.vue passes HTML that went through the quote extractor, which drops the
// email's <head> and with it every <style> block. Take the styles from the
// original message so the email keeps its look; lettersanitizer still filters them.
const messageContext = (() => {
  try {
    return useMessageContext();
  } catch {
    return null;
  }
})();

const originalHtml = computed(
  () => messageContext?.contentAttributes?.value?.email?.htmlContent?.full || ''
);

const extractStyles = html => {
  if (!html || !html.includes('<style') || typeof DOMParser === 'undefined') {
    return '';
  }
  const doc = new DOMParser().parseFromString(html, 'text/html');
  return [...doc.querySelectorAll('style')]
    .map(style => `<style>${style.textContent}</style>`)
    .join('');
};

const withOriginalStyles = html => {
  if (!html || html.includes('<style')) return html;
  const styles = extractStyles(originalHtml.value);
  return styles
    ? `<html><head>${styles}</head><body>${html}</body></html>`
    : html;
};

const MIN_HEIGHT = 40;
const frame = ref(null);
const height = ref(MIN_HEIGHT);
let resizeObserver = null;
let timers = [];

const BASE_STYLE = `
  html { overflow-x: auto; overflow-y: hidden; }
  html, body { margin: 0; padding: 0; background: #ffffff; color: #222222; }
  body {
    padding: 12px 16px;
    font-family: Arial, Helvetica, sans-serif;
    font-size: 14px;
    line-height: 1.45;
    overflow-wrap: break-word;
  }
  img { max-width: 100%; height: auto; }
  pre { white-space: pre-wrap; }
`;

const srcdoc = computed(() => {
  const body = sanitize(
    withOriginalStyles(props.html || ''),
    props.text || '',
    {
      id: 'cw-email-frame',
      allowedCssProperties: props.allowedCssProperties,
    }
  );
  return `<!DOCTYPE html><html><head><meta charset="utf-8"><base target="_blank"><style>${BASE_STYLE}</style></head><body>${body}</body></html>`;
});

const measure = () => {
  const doc = frame.value?.contentDocument;
  if (!doc?.documentElement) return;
  const contentHeight = Math.max(
    doc.documentElement.scrollHeight,
    doc.body?.scrollHeight || 0
  );
  height.value = Math.max(MIN_HEIGHT, contentHeight);
};

const cleanup = () => {
  resizeObserver?.disconnect();
  resizeObserver = null;
  timers.forEach(clearTimeout);
  timers = [];
};

const onLoad = () => {
  cleanup();
  measure();
  const doc = frame.value?.contentDocument;
  if (doc?.body && typeof ResizeObserver !== 'undefined') {
    resizeObserver = new ResizeObserver(measure);
    resizeObserver.observe(doc.body);
  }
  doc?.querySelectorAll('img').forEach(img => {
    if (!img.complete) img.addEventListener('load', measure, { once: true });
  });
  // Web fonts and late layout shifts.
  timers = [300, 1000, 3000].map(delay => setTimeout(measure, delay));
};

onBeforeUnmount(cleanup);
</script>

<template>
  <iframe
    ref="frame"
    class="cw-email-frame block w-full border-0 bg-white"
    :class="className"
    :style="{ height: `${height}px` }"
    :srcdoc="srcdoc"
    sandbox="allow-same-origin allow-popups allow-popups-to-escape-sandbox"
    referrerpolicy="no-referrer"
    @load="onLoad"
  />
</template>

<style lang="scss">
// The bubble pads its body; let the email frame use the full width instead.
[data-bubble-name='email'] section:has(.cw-email-frame) {
  padding: 0;

  > div > button {
    margin: 8px 12px;
  }
}
</style>
