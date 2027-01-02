// SPDX-FileCopyrightText: 2026 The TalkOver contributors
// SPDX-License-Identifier: Apache-2.0
import { defineConfig } from 'astro/config';
import starlight from '@astrojs/starlight';
import starlightLlmsTxt from 'starlight-llms-txt';

// The first cell of each row in a Markdown table names the row: as <th scope="row"> a screen reader can say it with
// the other cells. Added the way Starlight adds its own plugins, to the processor that Astro has by default.
const rowNames = {
  name: 'table-row-names',
  hooks: {
    'astro:config:setup': ({ config }) => {
      config.markdown.processor.options.hastPlugins.push({
        name: 'table-row-names',
        element: {
          filter: ['tr'],
          visit: (row, context) => {
            const cell = row.children.find((child) => child.type === 'element');
            if (cell?.tagName === 'td') context.replaceNode(cell, { ...cell, tagName: 'th', properties: { ...cell.properties, scope: 'row' } });
          },
        },
      });
    },
  },
};

export default defineConfig({
  // The repo name "talkover" is assumed; the base is also in scripts/check-a11y.mjs and the page links.
  site: 'https://jeltehomminga.github.io',
  base: '/talkover',
  vite: {
    plugins: [
      {
        // VoiceOver in Mobile Safari says "Current item" in place of the text it reached each time aria-current
        // moves in the table of contents as the page scrolls: Starlight's script and CSS for it use data-current.
        name: 'table-of-contents-without-aria-current',
        enforce: 'pre',
        transform: (code, id) =>
          id.includes('/@astrojs/starlight/') && id.includes('/TableOfContents/') ? code.replaceAll('aria-current', 'data-current') : undefined,
      },
    ],
  },
  integrations: [
    rowNames,
    starlight({
      title: 'TalkOver',
      // alt is empty because the site name stays next to the logo, as text.
      logo: { light: './src/assets/logo-light.svg', dark: './src/assets/logo-dark.svg', alt: '' },
      social: [{ icon: 'github', label: 'GitHub', href: 'https://github.com/jeltehomminga/talkover' }],
      customCss: ['./src/styles/custom.css'],
      components: {
        Search: './src/components/Search.astro',
        MarkdownContent: './src/components/MarkdownContent.astro',
        Footer: './src/components/Footer.astro',
        Hero: './src/components/Hero.astro',
      },
      plugins: [starlightLlmsTxt()], // llms.txt, llms-full.txt and llms-small.txt, for AI agents
      // Wrapped code needs no sideways scrolling, which a keyboard cannot reach in a plain <pre>.
      expressiveCode: { defaultProps: { wrap: true } },
      description: 'Walks an iOS app, an Android app or a web page with real VoiceOver in the iOS Simulator or real TalkBack on an Android emulator, and prints what it says, as JSON lines.',
      sidebar: [
        { slug: 'quick-start' },
        { slug: 'web-pages' },
        { slug: 'android' },
        { slug: 'transcripts' },
        { slug: 'how-it-works' },
        { slug: 'json-output' },
        { slug: 'javascript-api' },
        {
          label: 'Recipes',
          items: [
            { slug: 'recipes/customer-journey' },
            { slug: 'recipes/web-page' },
            { slug: 'recipes/react-native' },
            { slug: 'recipes/flutter' },
            { slug: 'recipes/swiftui' },
            { slug: 'recipes/uikit' },
            { slug: 'recipes/ai-agent' },
            { slug: 'recipes/ci' },
          ],
        },
        { slug: 'en-301-549' },
        { slug: 'related-tools' },
        { slug: 'limits' },
        { slug: 'faq' },
        { slug: 'accessibility' },
      ],
    }),
  ],
});
