# Licence texts

`notices.dart` extracts full licence texts for Rust crates (via `cargo metadata --locked --filter-platform <triple>`)
used by `scripts/package_cli.dart` when assembling the desktop CLI package (`licenses/rust/<tree>/<crate>-<version>/`
and `<tree>-crates.txt`).

`Apache-2.0.txt` and `MPL-2.0.txt` are the unmodified canonical texts copied from the `html5ever` and `cssparser`
crates; `MIT.txt` is the canonical MIT template populated with each crate's authors when no licence file is embedded.
