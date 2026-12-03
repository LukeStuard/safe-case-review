// Bundles each Lambda handler in src/handlers/<name>.ts into
// dist/<name>/index.mjs. Terraform zips each dist/<name> folder.
//
// Everything is bundled, AWS SDK included, so each function runs exactly
// the dependency versions in package-lock.json rather than whatever SDK
// version the Lambda runtime happens to ship.
import { build } from "esbuild";
import { readdirSync, rmSync } from "node:fs";
import { basename } from "node:path";

rmSync("dist", { recursive: true, force: true });

const handlers = readdirSync("src/handlers").filter((f) => f.endsWith(".ts"));

for (const file of handlers) {
  const name = basename(file, ".ts");
  await build({
    entryPoints: [`src/handlers/${file}`],
    outfile: `dist/${name}/index.mjs`,
    bundle: true,
    platform: "node",
    target: "node24",
    format: "esm",
    minify: true,
    // Parts of the AWS SDK are CommonJS and call require() for Node
    // built-ins at load time. An ESM bundle has no require(), so give it one.
    banner: {
      js: "import { createRequire } from 'node:module'; const require = createRequire(import.meta.url);",
    },
    sourcemap: false,
    logLevel: "info",
  });
}
