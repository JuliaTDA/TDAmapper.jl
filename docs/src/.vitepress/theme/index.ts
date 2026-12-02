import type { Theme } from 'vitepress'
import { enhanceAppWithTabs } from 'vitepress-plugin-tabs/client'
import VersionPicker from '../../components/VersionPicker.vue'
import Shell from './shell'
import 'virtual:mathjax-styles.css'
import './docstrings.css'

export default {
  extends: Shell,
  enhanceApp({ app }) {
    enhanceAppWithTabs(app)
    app.component('VersionPicker', VersionPicker)
  },
} satisfies Theme
