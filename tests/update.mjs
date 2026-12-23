import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { cpSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { test } from 'node:test';

function fixture(t) {
  const root = mkdtempSync(join(tmpdir(), 'ngp-update-'));
  t.after(() => rmSync(root, { recursive: true, force: true }));
  const bin = join(root, 'bin');
  mkdirSync(bin);

  return {
    root,
    stub(name, code) {
      writeFileSync(join(bin, name), `#!${process.execPath}\n${code}`, { mode: 0o755 });
    },
    run(command, ...args) {
      const result = spawnSync(command, args, {
        cwd: root,
        env: { ...process.env, PATH: `${bin}:${process.env.PATH}` },
        encoding: 'utf8',
      });
      assert.ifError(result.error);
      return result;
    },
  };
}

for (const fail of [false, true]) {
  test(`default update target ${fail ? 'reports a failed updater' : 'reports success'}`, t => {
    const { root, run } = fixture(t);
    const mkfile = new URL('../mkfile', import.meta.url);
    cpSync(mkfile, join(root, 'mkfile'));
    const paths = [...readFileSync(mkfile, 'utf8').matchAll(/pkgs\/[\w-]+\/update\.rc/g)];
    assert.ok(paths.length > 1);
    for (const [index, [path]] of paths.entries()) {
      mkdirSync(join(root, path, '..'), { recursive: true });
      const status = fail && index === 0 ? 1 : 0;
      writeFileSync(join(root, path), `#!/bin/sh\necho 'ran ${path}'\nexit ${status}\n`, { mode: 0o755 });
    }
    const result = run('9', 'mk');
    for (const [path] of paths) assert.ok(result.stdout.includes(`ran ${path}\n`), result.stderr);
    assert.equal(result.status === 0, !fail, result.stderr);
  });
}

for (const name of ['mcp-victorialogs', 'mcp-victoriatraces']) {
  for (const fail of [false, true]) {
    test(`${name}: ${fail ? 'keeps pins on download failure' : 'pins every platform'}`, t => {
      const { root, stub, run } = fixture(t);
      cpSync(new URL(`../pkgs/${name}/`, import.meta.url), root, { recursive: true });
      const pin = join(root, 'default.nix');
      const original = readFileSync(pin, 'utf8');
      const version = '9.9.9';

      stub('curl', `console.log(JSON.stringify({ tag_name: 'v${version}' }));`);
      stub('nix', `
        const asset = process.argv.at(-1).match(/_(Darwin|Linux)_(arm64|x86_64)\\.tar\\.gz$/);
        if (!asset || (${fail} && asset[0] === '_Darwin_x86_64.tar.gz')) process.exit(1);
        console.log(JSON.stringify({ hash: 'sha256-' + asset[1] + '-' + asset[2] }));
      `);

      const result = run('./update.rc');
      const updated = readFileSync(pin, 'utf8');
      if (fail) {
        assert.notEqual(result.status, 0);
        assert.equal(updated, original);
        return;
      }

      assert.equal(result.status, 0, result.stderr);
      assert.ok(updated.includes(`version = "${version}";`));
      for (const os of ['Darwin', 'Linux']) {
        for (const arch of ['arm64', 'x86_64']) {
          assert.ok(updated.includes(`os = "${os}";\n      arch = "${arch}";\n      hash = "sha256-${os}-${arch}";`));
        }
      }
    });
  }
}

test('tranquil-pds verifies the updated vendor pin', t => {
  const { root, stub, run } = fixture(t);
  const name = 'tranquil-pds';
  const pkg = join(root, 'pkgs', name);
  cpSync(new URL(`../pkgs/${name}/`, import.meta.url), pkg, { recursive: true });
  const hash = 'sha256-new';
  const system = 'x86_64-linux';
  stub('nix', `
    const args = process.argv.slice(2);
    if (args[0] === 'flake') process.exit(0);
    if (args[0] === 'eval') return console.log('${system}');
    if (args.includes('--expr')) {
      console.error('got: ${hash}');
      process.exit(1);
    }
    if (!args.includes('path:.#checks.${system}.${name}-vendor')) process.exit(2);
  `);
  const result = run('./pkgs/tranquil-pds/update.rc');
  assert.equal(result.status, 0, result.stderr);
  assert.ok(readFileSync(join(pkg, 'default.nix'), 'utf8').includes(`cargoHash = "${hash}";`));
});

test('mr-boxington updater updates version, source hash, and cargoHash', t => {
  const { root, stub, run } = fixture(t);
  const pkg = join(root, 'pkgs', 'mr-boxington');
  cpSync(new URL('../pkgs/mr-boxington/', import.meta.url), pkg, { recursive: true });
  const version = '9.9.9';
  const srcHash = 'sha256-srcHashTest=';
  const cargoHash = 'sha256-cargoHashTest=';

  stub('git', `console.log('deadbeef\\trefs/tags/v${version}');`);
  stub('nix', `
    const args = process.argv.slice(2);
    if (args[0] === 'store' && args[1] === 'prefetch-file') {
      console.log(JSON.stringify({ hash: '${srcHash}', storePath: '/nix/store/fake-source' }));
      process.exit(0);
    }
    if (args[0] === 'build') {
      console.error('got:    ${cargoHash}');
      process.exit(1);
    }
    process.exit(2);
  `);

  const result = run('./pkgs/mr-boxington/update.rc');
  assert.equal(result.status, 0, result.stderr);
  const updated = readFileSync(join(pkg, 'default.nix'), 'utf8');
  assert.ok(updated.includes(`version = "${version}";`));
  assert.ok(updated.includes(`hash = "${srcHash}";`));
  assert.ok(updated.includes(`cargoHash = "${cargoHash}";`));
});

test('deslop-please updater updates version, source hash, and cargoHash', t => {
  const { root, stub, run } = fixture(t);
  const pkg = join(root, 'pkgs', 'deslop-please');
  cpSync(new URL('../pkgs/deslop-please/', import.meta.url), pkg, { recursive: true });
  const version = '9.9.9';
  const srcHash = 'sha256-deslopSrcHashTest=';
  const cargoHash = 'sha256-deslopCargoHashTest=';

  stub('git', `console.log('deadbeef\\trefs/tags/v${version}');`);
  stub('nix', `
    const args = process.argv.slice(2);
    if (args[0] === 'store' && args[1] === 'prefetch-file') {
      console.log(JSON.stringify({ hash: '${srcHash}', storePath: '/nix/store/fake-deslop-source' }));
      process.exit(0);
    }
    if (args[0] === 'build') {
      console.error('got:    ${cargoHash}');
      process.exit(1);
    }
    process.exit(2);
  `);

  const result = run('./pkgs/deslop-please/update.rc');
  assert.equal(result.status, 0, result.stderr);
  const updated = readFileSync(join(pkg, 'default.nix'), 'utf8');
  assert.ok(updated.includes(`version = "${version}";`));
  assert.ok(updated.includes(`hash = "${srcHash}";`));
  assert.ok(updated.includes(`cargoHash = "${cargoHash}";`));
});

test('noalloc updater updates version, rev, source hash, and vendorHash', t => {
  const { root, stub, run } = fixture(t);
  const pkg = join(root, 'pkgs', 'noalloc');
  cpSync(new URL('../pkgs/noalloc/', import.meta.url), pkg, { recursive: true });
  const rev = '1234567890abcdef1234567890abcdef12345678';
  const date = '2026-12-31';
  const srcHash = 'sha256-noallocSrcHashTest=';
  const vendorHash = 'sha256-noallocVendorHashTest=';

  stub('git', `console.log('${rev}\\tHEAD');`);
  stub('curl', `console.log(JSON.stringify({ commit: { committer: { date: '${date}T12:00:00Z' } } }));`);
  stub('nix', `
    const args = process.argv.slice(2);
    if (args[0] === 'store' && args[1] === 'prefetch-file') {
      console.log(JSON.stringify({ hash: '${srcHash}', storePath: '/nix/store/fake-noalloc-source' }));
      process.exit(0);
    }
    if (args[0] === 'build') {
      console.error('got:    ${vendorHash}');
      process.exit(1);
    }
    process.exit(2);
  `);

  const result = run('./pkgs/noalloc/update.rc');
  assert.equal(result.status, 0, result.stderr);
  const updated = readFileSync(join(pkg, 'default.nix'), 'utf8');
  assert.ok(updated.includes(`version = "0-unstable-${date}";`));
  assert.ok(updated.includes(`rev = "${rev}";`));
  assert.ok(updated.includes(`hash = "${srcHash}";`));
  assert.ok(updated.includes(`vendorHash = "${vendorHash}";`));
});
