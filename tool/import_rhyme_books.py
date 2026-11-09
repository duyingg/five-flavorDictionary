"""Compatibility entry point for the text-only resource builder."""
from pathlib import Path
import runpy

runpy.run_path(str(Path(__file__).with_name("build_rhyme_books_text.py")), run_name="__main__")
