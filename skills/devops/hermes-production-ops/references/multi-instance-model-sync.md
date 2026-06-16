# Multi-Instance Model Sync — Full Reference

## When to Use
- Multiple Hermes profiles on one server, each with independent config.yaml/.env
- Need to unify model provider chain and fallback config across all instances

## Steps
1. List all hermes service files: `ls ~/.config/systemd/user/*hermes*`
2. Note each service's `HERMES_HOME` path
3. Edit each `config.yaml` (model section, providers, fallback_providers)
4. Edit each `.env` (API keys, base URLs)
   - Profile instances store .env under `profiles/<name>/`, not in main directory
5. Restart each via systemd

## This Skill Also Covered
- weelinking Key分组绑定 rules
- Gateway may not listen on HTTP — cannot curl localhost for verification
- Use journalctl + third-party API curl for testing
