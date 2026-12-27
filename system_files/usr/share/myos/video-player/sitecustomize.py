# Keeps the video player from freezing when it opens a video.
#
# When a video player starts, the bar asks it for its volume, among other things. Showtime 50.1.1 then asks the part
# that is just building the picture. That part waits for the window, and the window waits for the answer: both wait
# forever, and no window ever appears. Seen in 8 of 48 videos opened from the file manager.
# Here the volume comes from the last message about it instead. Showtime does the same since its version after 50.1.1.
#
# Python reads a file of this name by itself, through PYTHONPATH in the file "access" next to it. If anything in here
# does not fit a newer version, the player starts as its makers wrote it.
import importlib.machinery
import importlib.util
import os
import sys


def run_the_other_one():
    """Python reads only the first file of this name. The box has its own, and without it the player finds no part of itself."""
    here = os.path.dirname(os.path.realpath(__file__))
    folders = [folder for folder in sys.path if os.path.realpath(folder) != here]
    spec = importlib.machinery.PathFinder.find_spec("sitecustomize", folders)
    if spec and spec.loader:
        spec.loader.exec_module(importlib.util.module_from_spec(spec))


run_the_other_one()


def remember_volume(play_module):
    from gi.repository import GstAudio, GstPlay

    linear = GstAudio.StreamVolumeFormat.LINEAR
    last = [1.0]
    original = play_module.Messenger._on_play_bus_message

    def on_message(self, bus, message):
        if GstPlay.PlayMessage.parse_type(message) == GstPlay.PlayMessage.VOLUME_CHANGED:
            last[0] = GstPlay.PlayMessage.parse_volume_changed(message)
        original(self, bus, message)

    play_module.Messenger._on_play_bus_message = on_message
    GstPlay.Play.get_volume = lambda play: last[0]
    GstAudio.StreamVolume.get_volume = lambda stream, unit: GstAudio.StreamVolume.convert_volume(linear, unit, last[0])


class WhenPlayerLoads:
    """Waits until the player loads its file play.py, and adds the change right after it."""

    @staticmethod
    def find_spec(name, path=None, target=None):
        if name != "showtime.play":
            return None
        sys.meta_path.remove(WhenPlayerLoads)
        spec = importlib.util.find_spec(name)
        run = spec.loader.exec_module

        def exec_module(module):
            run(module)
            try:
                remember_volume(module)
            except Exception as problem:
                print("The change against freezing does not fit this version:", problem, file=sys.stderr)

        spec.loader.exec_module = exec_module
        return spec


sys.meta_path.insert(0, WhenPlayerLoads)
