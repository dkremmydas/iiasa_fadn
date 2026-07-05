# GLOBIOM FADN module

FADN layer for IIASA GLOBIOM.

## Purpose

This repository turns EU Farm Accountancy Data Network (FADN) farm-level accounting data into per-hectare production costs for the GLOBIOM agricultural model — broken down by crop, production system (subsistence, low-input, high-input, irrigated) and NUTS2 region.

## How it works, in brief

FADN reports costs at the farm level, not per crop, so the pipeline imports and cleans the raw FADN data, then statistically allocates each farm's costs down to the individual crops it grows, aggregates and maps the results onto GLOBIOM's own crop/region/production-system classification, and validates the outcome against an independent benchmark.

For the full methodology, data preparation steps, model specification, configuration reference, and installation instructions, see [`TECHNICAL_NOTE.md`](TECHNICAL_NOTE.md).

## Usage

- `run_all.bat` — runs the full pipeline in sequence
- Individual steps can also be run directly through Rscript or RStudio
