<script setup lang="ts">
import { computed } from 'vue'
import { useData, withBase } from 'vitepress'

type Link = { text: string; link: string; detail?: string }
type Landing = {
  heading: string
  summary: string
  actions: Link[]
  figure: Link & { alt: string }
  guides: Link[]
}

const { frontmatter } = useData()
const landing = computed(() => frontmatter.value.landing as Landing)
</script>

<template>
  <div v-if="landing" class="package-landing">
    <section class="package-hero">
      <div class="package-intro">
        <h1>{{ landing.heading }}</h1>
        <p>{{ landing.summary }}</p>
        <div class="package-actions">
          <a v-for="(action, index) in landing.actions" :key="action.link"
             :class="{ primary: index === 0 }" :href="withBase(action.link)">
            {{ action.text }} <span v-if="index === 0" aria-hidden="true">→</span>
          </a>
        </div>
      </div>
      <figure class="package-figure">
        <a :href="withBase(landing.figure.link)">
          <img :src="withBase('/cover.webp')" :alt="landing.figure.alt" width="1100" height="620">
        </a>
        <figcaption>
          <a :href="withBase(landing.figure.link)">{{ landing.figure.text }} <span aria-hidden="true">→</span></a>
        </figcaption>
      </figure>
    </section>

    <nav v-if="landing.guides.length" class="package-guides" aria-label="Documentation entry points">
      <a v-for="guide in landing.guides" :key="guide.link" :href="withBase(guide.link)">
        <strong>{{ guide.text }} <span aria-hidden="true">→</span></strong>
        <span>{{ guide.detail }}</span>
      </a>
    </nav>
  </div>
</template>

<style scoped>
.package-landing {
  max-width: 1260px;
  margin-inline: auto;
  padding: clamp(30px, 6vw, 78px) clamp(24px, 5vw, 60px) 12px;
}

.package-hero {
  display: grid;
  grid-template-columns: minmax(0, 1fr) minmax(0, 1.12fr);
  align-items: center;
  gap: clamp(26px, 4.5vw, 64px);
}

.package-intro h1 {
  max-width: 16ch;
  font: 600 clamp(2.6rem, 5.1vw, 4.4rem) / 1.02 var(--jtd-font-display);
  letter-spacing: -.052em;
  text-wrap: balance;
}

.package-intro p {
  max-width: 38ch;
  margin-top: 20px;
  color: var(--vp-c-text-2);
  font-size: clamp(1.12rem, 1.8vw, 1.32rem);
  line-height: 1.42;
}

.package-actions { display: flex; flex-wrap: wrap; gap: 10px; margin-top: 24px; }

.package-actions a {
  display: inline-flex;
  align-items: center;
  gap: 12px;
  min-height: 44px;
  padding: 8px 15px;
  border: 1px solid var(--vp-c-divider);
  border-radius: 6px;
  font-weight: 650;
}

.package-actions .primary {
  border-color: var(--vp-c-brand-3);
  background: var(--vp-c-brand-3);
  color: #fff;
}

.package-actions a:hover { border-color: var(--vp-c-brand-1); text-decoration: underline; text-underline-offset: .22em; }

.package-figure {
  margin: 0;
  overflow: hidden;
  border: 1px solid var(--vp-c-divider);
  border-radius: 12px;
  background: var(--vp-c-bg-alt);
}

.package-figure > a { display: block; }
.package-figure > a:focus-visible { outline-offset: -3px; }

.package-figure img {
  display: block;
  width: 100%;
  height: auto;
  background: #faf9fc;
}

.package-figure figcaption {
  padding: 9px 15px;
  border-top: 1px solid var(--vp-c-divider);
  color: var(--vp-c-brand-1);
  font-weight: 650;
}

.package-figure figcaption a:hover { text-decoration: underline; text-underline-offset: .22em; }

.package-guides {
  display: grid;
  grid-template-columns: repeat(3, minmax(0, 1fr));
  gap: 26px;
  margin-top: clamp(27px, 4vw, 49px);
  padding-block: 18px;
  border-block: 1px solid var(--vp-c-divider);
}

.package-guides a { display: grid; gap: 3px; align-content: start; }
.package-guides strong { font-size: 1.13rem; font-weight: 700; }
.package-guides strong span { margin-inline-start: 4px; color: var(--vp-c-brand-1); }
.package-guides a > span { max-width: 33ch; color: var(--vp-c-text-2); line-height: 1.38; }
.package-guides a:hover strong { color: var(--vp-c-brand-1); text-decoration: underline; text-underline-offset: .22em; }

@media (max-width: 850px) {
  .package-hero { grid-template-columns: minmax(0, 1fr); }
  .package-figure { width: min(100%, 650px); }
}

@media (max-width: 585px) {
  .package-guides { grid-template-columns: minmax(0, 1fr); gap: 15px; }
}
</style>
