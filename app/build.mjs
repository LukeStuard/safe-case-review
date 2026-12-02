// Bundles each Lambda handler in src/handlers/<name>.ts into
// dist/<name>/index.mjs. Terraform zips each dist/<name> folder.
//
// The AWS SDK v3 ships with the Lambda Node.js runtime, so it's left
// out of the bundle (external); everything else (jose, our lib code) is
// bundled in.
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
    external: ["@aws-sdk/*"],
    minify: false,
    sourcemap: false,
    logLevel: "info",
  });
}
