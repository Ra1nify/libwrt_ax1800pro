-- Minimal AdGuard Home configuration.
-- AdGuard Home fills in every missing option with its own built-in defaults
-- on startup, so this file is intentionally minimal and never goes stale.
-- No users are defined here, so the web interface has no authentication
-- until you create a user (setup wizard or the users section).
return [[# Minimal AdGuard Home configuration.
# AdGuard Home fills in every missing option with its own defaults on startup.
# Adjust the listen addresses below to match your network.
http:
  address: 0.0.0.0:3000
dns:
  bind_hosts:
    - 0.0.0.0
  port: 53
]]
