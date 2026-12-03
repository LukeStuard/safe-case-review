# ADR 004: Bundling the AWS SDK into each Lambda

**Status:** Accepted (December 2026)

## Context

The Node.js Lambda runtimes include a copy of AWS SDK for JavaScript v3, so functions can use it without shipping it. That copy is whatever version AWS has put in the runtime, and AWS updates it on its own schedule.

The Lambdas are written in TypeScript and bundled with esbuild into ES modules.

## Decision

Bundle the SDK clients each function uses into that function's package, at the versions pinned in `package-lock.json`.

## Reasons

1. **The code that runs is the code that was tested.** The SDK version is fixed by the lockfile, not by when AWS last updated the runtime.
2. **Deploys are reproducible.** Rebuilding from the same commit produces the same bundle.
3. **Only what's used ships.** esbuild tree-shakes the modular v3 clients, so each function carries just the clients it imports.

## What using the runtime SDK would have done better

- **Smaller packages and simpler builds.** The SDK could be marked external, and the bundles would be a fraction of the size.
- **Security patches without a redeploy.** AWS updates the runtime copy; a bundled copy only changes when I update the lockfile and redeploy.
- **No ESM interop issues** (see below).

## Consequences

- **The ESM `require` crash.** The SDK's CommonJS code calls `require` for Node built-ins, which doesn't exist in an ES module. Every function failed on cold start with `Dynamic require of "node:https" is not supported` until the esbuild config added a banner that defines `require` with `createRequire(import.meta.url)`.
- **SDK updates are my job.** Dependency updates have to be checked and redeployed on a schedule.
- **Auto-instrumentation can't see the SDK.** Tools that patch modules as they load (X-Ray's and OpenTelemetry's automatic instrumentation) don't reach code already inlined in a bundle. This shaped ADR 005.
