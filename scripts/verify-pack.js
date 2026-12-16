import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { copyFileSync, mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";

const dir = mkdtempSync(join(tmpdir(), "entur-pack-"));
try {
  // npm 10/11 return an array; npm 12 keys the result by package name.
  const output = execFileSync(process.execPath, [
    process.env.npm_execpath, "pack", "--ignore-scripts", "--json", "--pack-destination", dir,
  ]);
  const [pkg] = Object.values(JSON.parse(output));
  const required = new Set(["package.json", "README.md", "LICENSE", "CHANGELOG.md", "bin/entur.js"]);
  for (const { path } of pkg.files) {
    assert(required.delete(path) || /^src\/(?:[\w.-]+\/)*[\w.-]+\.js$/.test(path),
      `Unexpected package file: ${path}`);
  }
  assert.equal(required.size, 0, `Missing package files: ${[...required].join(", ")}`);

  execFileSync("tar", ["-xzf", pkg.filename], { cwd: dir });
  const cli = join(dir, "package", "bin", "entur.js");
  const version = execFileSync(process.execPath, [cli, "--version"], { encoding: "utf8" });
  assert.equal(version.trim(), `entur ${pkg.version}`);
  execFileSync(process.execPath, [cli, "--help"]);
  if (process.argv[2] === "--retain") {
    copyFileSync(join(dir, pkg.filename), pkg.filename);
  }
  console.log(`Verified ${pkg.filename} (${pkg.files.length} files)`);
} finally {
  rmSync(dir, { recursive: true, force: true });
}
