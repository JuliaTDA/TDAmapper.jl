import { defineConfig } from 'vitepress'
import { tabsMarkdownPlugin } from 'vitepress-plugin-tabs'
import footnote from 'markdown-it-footnote'
import { mathjaxPlugin } from './mathjax-plugin'
import { juliaReplTransformer } from './julia-repl-transformer'
import { guide, example, reference, referenceLabel, versioned, sourcePath } from './site.mts'

const { base } = { base: 'REPLACE_ME_DOCUMENTER_VITEPRESS' }
const mathjax = mathjaxPlugin()
const publishing = versioned && base !== '/'

export default defineConfig({
  base,
  outDir: 'REPLACE_ME_DOCUMENTER_VITEPRESS',
  title: 'REPLACE_ME_DOCUMENTER_VITEPRESS',
  description: 'REPLACE_ME_DOCUMENTER_VITEPRESS',
  srcExclude: ['assets/**'],
  head: [
    ['link', { rel: 'icon', href: `${base}logo.png` }],
    ...(publishing ? [
      ['script', { src: 'REPLACE_ME_DOCUMENTER_VITEPRESS_VERSIONS_JS' }],
      ['script', { src: `${base}siteinfo.js` }],
    ] as const : []),
  ],
  markdown: {
    codeTransformers: [juliaReplTransformer()],
    config(md) {
      md.use(tabsMarkdownPlugin)
      md.use(footnote)
      mathjax.markdownConfig(md)
    },
    theme: { light: 'github-light', dark: 'github-dark' },
  },
  vite: {
    plugins: [mathjax.vitePlugin],
    define: { __DEPLOY_ABSPATH__: JSON.stringify('REPLACE_ME_DOCUMENTER_VITEPRESS_DEPLOY_ABSPATH') },
  },
  themeConfig: {
    logo: { src: '/logo.png', width: 32, height: 32 },
    outline: [2, 3],
    search: { provider: 'local' },
    nav: [
      { text: 'Guide', link: guide },
      { text: 'Examples', link: example },
      { text: referenceLabel, link: reference },
      { text: 'JuliaTDA', link: 'https://juliatda.github.io/JuliaTDA.jl/dev/' },
      ...(publishing ? [{ component: 'VersionPicker' }] : []),
    ],
    sidebar: 'REPLACE_ME_DOCUMENTER_VITEPRESS',
    editLink: { pattern: sourcePath },
    socialLinks: [{ icon: 'github', link: 'REPLACE_ME_DOCUMENTER_VITEPRESS' }],
    footer: { message: 'Part of the JuliaTDA ecosystem' },
  },
})
