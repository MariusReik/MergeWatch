import js from '@eslint/js';
import tseslint from 'typescript-eslint';

export default tseslint.config(
  { ignores: ['dist/', 'coverage/', 'node_modules/'] },
  js.configs.recommended,
  ...tseslint.configs.recommended,
  {
    // ADR-001: the engine must stay free of delivery-layer imports so it can
    // run from a webhook, the CLI, or the batch re-scorer unchanged.
    files: ['src/engine/**/*.ts'],
    rules: {
      'no-restricted-imports': ['error', { patterns: ['probot', '@octokit/*'] }],
    },
  },
);
