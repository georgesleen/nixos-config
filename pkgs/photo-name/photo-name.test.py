import importlib.util
import sys
import tempfile
import unittest
from pathlib import Path

spec = importlib.util.spec_from_file_location("photo_name", sys.argv[1])
photo = importlib.util.module_from_spec(spec)
spec.loader.exec_module(photo)


def touch(directory, *names):
    for name in names:
        (Path(directory) / name).touch()
    return [Path(directory) / name for name in names]


class SlugTests(unittest.TestCase):
    def test_punctuation_becomes_underscores(self):
        self.assertEqual(
            photo.slug("Rohde & Schwarz HMP2030 power supply"), "rohde_schwarz_hmp2030_power_supply"
        )

    def test_long_description_is_cut_without_a_trailing_underscore(self):
        result = photo.slug("word " * 30)
        self.assertLessEqual(len(result), photo.MAX_SLUG_CHARS)
        self.assertFalse(result.endswith("_"))

    def test_nothing_usable_gives_empty(self):
        self.assertEqual(photo.slug(" -- "), "")


class ExifDateTests(unittest.TestCase):
    def test_first_valid_date_wins(self):
        self.assertEqual(
            photo.exif_date(["0000:00:00 00:00:00", "2026:11:19 09:12:00"]), "2026-11-19"
        )

    def test_no_date_gives_none(self):
        self.assertIsNone(photo.exif_date(["", "garbage"]))


class GroupTests(unittest.TestCase):
    def test_live_photo_pair_shares_a_group_image_first(self):
        files = [Path("d/IMG_0001.MOV"), Path("d/IMG_0001.HEIC"), Path("d/IMG_0002.jpeg")]
        self.assertEqual(
            photo.groups(files),
            [[Path("d/IMG_0001.HEIC"), Path("d/IMG_0001.MOV")], [Path("d/IMG_0002.jpeg")]],
        )

    def test_image_leads_even_when_the_video_sorts_first(self):
        files = [Path("d/IMG_0001.m4v"), Path("d/IMG_0001.png")]
        self.assertEqual(photo.groups(files)[0][0], Path("d/IMG_0001.png"))

    def test_named_and_non_media_files_are_skipped(self):
        files = [Path("d/2026-11-19_bench.jpeg"), Path("d/IMG_0001.AAE"), Path("d/notes.txt")]
        self.assertEqual(photo.groups(files), [])

    def test_same_stem_in_other_directories_is_not_grouped(self):
        self.assertEqual(len(photo.groups([Path("a/IMG_0001.jpeg"), Path("b/IMG_0001.jpeg")])), 2)


class GeneratedNameTests(unittest.TestCase):
    GENERATED = [
        "IMG_3695.jpeg", "IMG_3695 (2).jpeg", "DSC_0001.JPG", "GOPR5869.JPG", "P7200256.JPG",
        "AFXT7445.JPG", "2BDEE500-FEEA-4AC8-B55E-4EE071B9D4CE.jpg",
        "ee3406fe5ec813b1987ad67e37e5cd6fb4f620e6.jpg", "AF1QipOXLw9k74N8Dz-79=w4804-h3330.jpg",
        "20190518_155059.jpg", "2026-02-03_21-25-27.png", "Screenshot From 2026-02-01 23-46-28.png",
        "Screenshot (2).png", "slideshow_001.mp4", "20250822DEAA0001D015 2.jpg",
        "362A2134 (2) 2.jpg", "P8230094_2.JPG", "IMG_E0296.JPG", "VID_20150816_101054.MP4",
        "IMG_20240626_153725478_HDR_Original.JPG", "Screenshot_20261115-022734.png",
        "2026-12-28 16.48.59.png",
    ]
    NAMED = [
        "grandma.MOV", "cloud-chamber.MP4", "ENPH_logo.jpg", "beautiful sketch.jpg",
        "F5GSCairn.png", "2026-11-19_rohde_schwarz_hmp2030.jpeg", "Semi Complete Clock 2.jpg", "GOPR5882 - frame at 2m56s.jpg", "SUBC Team Picture.jpg",
        "SLEEN.GEORGE.75138408_CRUCIBLE.JPG", "library_hero_blur.jpg",
    ]

    def test_generated_names(self):
        for name in self.GENERATED:
            self.assertTrue(photo.is_generated(Path(name)), name)

    def test_names_a_person_chose(self):
        for name in self.NAMED:
            self.assertFalse(photo.is_generated(Path(name)), name)


class NameDateTests(unittest.TestCase):
    def test_dashed_and_compact_dates(self):
        self.assertEqual(photo.name_date("Screenshot From 2026-02-01 23-46-28"), "2026-02-01")
        self.assertEqual(photo.name_date("20190518_155059"), "2019-05-18")

    def test_numbers_that_are_not_dates(self):
        self.assertIsNone(photo.name_date("IMG_3695"))
        self.assertIsNone(photo.name_date("P7200256"))


class PlanMovesTests(unittest.TestCase):
    def test_group_shares_one_stem_with_lowercase_extensions(self):
        with tempfile.TemporaryDirectory() as tmp:
            files = touch(tmp, "IMG_0001.HEIC", "IMG_0001.MOV")
            moves = photo.plan_moves(files, Path(tmp), "2026-11-19", "bench")
            self.assertEqual(
                [new.name for _, new in moves],
                ["2026-11-19_bench.heic", "2026-11-19_bench.mov"],
            )

    def test_clash_on_any_extension_moves_the_whole_group(self):
        with tempfile.TemporaryDirectory() as tmp:
            touch(tmp, "2026-11-19_bench.mov")
            files = touch(tmp, "IMG_0001.HEIC", "IMG_0001.MOV")
            moves = photo.plan_moves(files, Path(tmp), "2026-11-19", "bench")
            self.assertEqual(
                [new.name for _, new in moves],
                ["2026-11-19_bench_2.heic", "2026-11-19_bench_2.mov"],
            )

    def test_without_a_name_files_keep_their_own_free_name(self):
        with tempfile.TemporaryDirectory() as tmp, tempfile.TemporaryDirectory() as into:
            touch(into, "IMG_0001.HEIC")
            files = touch(tmp, "IMG_0001.HEIC")
            moves = photo.plan_moves(files, Path(into), None, None)
            self.assertEqual(moves[0][1], Path(into) / "IMG_0001_2.HEIC")


class MediaFilesTests(unittest.TestCase):
    def test_directories_are_walked_skipping_hidden_entries(self):
        with tempfile.TemporaryDirectory() as tmp:
            (Path(tmp) / "sub").mkdir()
            (Path(tmp) / ".cache").mkdir()
            touch(tmp, "a.jpeg", ".hidden.jpeg", "sub/b.mov", ".cache/c.jpeg")
            names = [p.relative_to(tmp).as_posix() for p in photo.media_files([tmp])]
            self.assertEqual(names, ["a.jpeg", "sub/b.mov"])


class UnloadTests(unittest.TestCase):
    def unloads_for(self, count):
        unloads = []
        saved = photo.name_group, photo.unload
        photo.name_group = lambda files, *rest: []
        photo.unload = lambda host, model: unloads.append(model)
        try:
            with tempfile.TemporaryDirectory() as tmp:
                touch(tmp, *(f"IMG_{n:04}.jpeg" for n in range(count)))
                photo.main([tmp])
        finally:
            photo.name_group, photo.unload = saved
        return len(unloads)

    def test_model_unloads_every_unload_every_groups_and_at_the_end(self):
        self.assertEqual(self.unloads_for(2 * photo.UNLOAD_EVERY + 1), 3)

    def test_a_run_ending_on_a_periodic_unload_does_not_unload_twice(self):
        self.assertEqual(self.unloads_for(photo.UNLOAD_EVERY), 1)

    def test_a_short_run_still_unloads_once(self):
        self.assertEqual(self.unloads_for(1), 1)

    def test_an_empty_run_does_not_unload(self):
        self.assertEqual(self.unloads_for(0), 0)

    def test_a_failed_unload_does_not_stop_the_run(self):
        saved = photo.unload
        photo.unload = lambda host, model: (_ for _ in ()).throw(OSError("refused"))
        try:
            photo.try_unload("", "m")
        finally:
            photo.unload = saved


class NameGroupTests(unittest.TestCase):
    def name_one(self, filename, description):
        saved = photo.preview_jpeg, photo.describe, photo.taken_date
        photo.preview_jpeg = lambda path, out: None
        photo.describe = lambda jpeg, host, model: description
        photo.taken_date = lambda path: "2026-09-12"
        try:
            with tempfile.TemporaryDirectory() as tmp:
                files = touch(tmp, filename)
                [(_, new)] = photo.name_group(files, None, "", "", dry_run=True)
                return new.name
        finally:
            photo.preview_jpeg, photo.describe, photo.taken_date = saved

    def test_description_names_the_file(self):
        self.assertEqual(self.name_one("IMG_0001.jpeg", "Desk lamp"), "2026-09-12_desk_lamp.jpeg")

    def test_description_without_letters_gives_a_name_that_is_not_generated(self):
        name = self.name_one("IMG_0001.png", "1 2")
        self.assertEqual(name, "2026-09-12_image.png")
        self.assertFalse(photo.is_generated(Path(name)))


class FolderDateTests(unittest.TestCase):
    def test_month_folder_gives_its_first_day(self):
        self.assertEqual(photo.folder_date(Path("/m/Pictures/2023-09/TQLV1651.MOV")), "2023-09-01")

    def test_nearest_month_folder_wins(self):
        self.assertEqual(photo.folder_date(Path("/m/2022-01/2023-09/a.jpg")), "2023-09-01")

    def test_other_folders_give_none(self):
        self.assertIsNone(photo.folder_date(Path("/m/SUBC 2025/2023-13/a.jpg")))


if __name__ == "__main__":
    unittest.main(argv=sys.argv[:1])
