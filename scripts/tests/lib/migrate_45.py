#!/usr/bin/env python3
"""Runs zlyme-migrate-45 on a scratch card. The tool itself has fixed paths.

usage: migrate_45_driver.py TOOL [ACTION]
ZLYME_CONFIG_ROOT, ZLYME_RUN_DIR and ZLYME_CONFIG_CHECK name the scratch paths.
ZLYME_STOP_AFTER ends the process at that rename, like a power cut.
"""
import importlib.machinery
import importlib.util
import os
import sys


def stopping(real, left):
    def call(*args, **kwargs):
        left[0] -= 1
        if left[0] < 0:
            os._exit(9)
        return real(*args, **kwargs)
    return call


tool = sys.argv.pop(1)
loader = importlib.machinery.SourceFileLoader("zlyme_migrate_45", tool)
spec = importlib.util.spec_from_loader(loader.name, loader)
module = importlib.util.module_from_spec(spec)
loader.exec_module(module)

run = os.environ["ZLYME_RUN_DIR"]
config = os.environ["ZLYME_CONFIG_ROOT"]
module.RUN = run
module.LIBRARIES = run + "/libraries"
module.VOLUMES = run + "/library-volumes"
module.CHECK = os.environ["ZLYME_CONFIG_CHECK"]
module.STAGE = os.environ.get("ZLYME_RESTORE_STAGE", config + "/zlyme/restore-stage") + "/.config"
module.work_on(config)
if "ZLYME_STOP_AFTER" in os.environ:
    left = [int(os.environ["ZLYME_STOP_AFTER"])]
    os.rename, os.replace = stopping(os.rename, left), stopping(os.replace, left)
try:
    sys.exit(module.main())
except OSError as error:
    module.note(str(error))
    sys.exit(1)
