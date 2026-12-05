# Report: naming the marketplace repository

2026-12-05. Evidence for the open decision in `TODO.md` on renaming the
`claude-plugins` marketplace, which will also serve Codex (step 6 of
`plans/2026-12-05-codex-port.md`). My human partner wants "agents" in the name,
for purpose and vendor neutrality, and floated `agents-plugins`.

## Method

`gh api search/code` over GitHub:

- `filename:marketplace.json path:.claude-plugin`, ten pages of 100: 869
  unique repositories, the most the search returns, so a sample.
- `filename:marketplace.json path:.agents/plugins`: 281 unique repositories,
  likely the whole set (under the 1000-hit ceiling).

Counts are by repository name. Search ranking is arbitrary.

## Findings

- No catalog name dominates: most marketplace files sit inside a product or
  skills repository rather than a catalog of its own.
- Claude form (869): 33 names end in `-plugins`, 5 are exactly
  `claude-plugins`; 30 contain `marketplace`; 6 are exactly `agent-plugins`,
  12 contain `agent-plugin` in either number.
- Codex form (281): 2 are exactly `agent-plugins`, 2 `plugins`, 1
  `codex-plugins`, 3 end in `-marketplace`.
- Exactly `agent-plugins`, both forms: 8.
- `agents-plugins`: 0 in either set.
- The Agent Plugins spec (agent-plugins.org) titles itself "Agent Plugins" and
  names no catalog convention.

## Conclusion

Among dedicated catalogs the `-plugins` family leads. For a vendor-neutral
multi-host catalog, `agent-plugins` is the established form and matches the
spec's title; `agents-plugins` would be the only one of its kind.
Recommendation: `ddaanet/agent-plugins`.
