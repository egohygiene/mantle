#!/usr/bin/env bats
# Behavioral tests for bin/extract-frames.

setup() {
	load 'helpers/environment'
	load 'helpers/assertions'
	load 'helpers/stubs'
	bin_test_setup
	WORK_DIR="${BIN_TEST_HOME}/work"
	mkdir -p "${WORK_DIR}"
	REAL_FFMPEG="$(command -v ffmpeg || true)"
	REAL_FFPROBE="$(command -v ffprobe || true)"
}

teardown() {
	bin_test_teardown
}

@test "extract-frames --help exits 0 and prints usage" {
	run_bin extract-frames --help
	assert_success
	assert_output_contains "Usage"
}

@test "extract-frames --version exits 0 and prints a version" {
	run_bin extract-frames --version
	assert_success
	assert_valid_version
}

@test "extract-frames unknown option exits non-zero" {
	run_bin extract-frames --no-such-flag
	assert_failure
}

@test "extract-frames exits non-zero when ffmpeg is unavailable" {
	make_stub "ffmpeg" 127 ""
	run_bin extract-frames input.mp4
	assert_failure
}

@test "extract-frames requires an input file argument" {
	run_bin extract-frames
	assert_failure
}

# @description Build seven distinct solid-color frames without network or private media.
# @arg $1 string Optional pixel aspect ratio, default 1.
make_synthetic_clip() {
	[[ -n "$REAL_FFMPEG" && -n "$REAL_FFPROBE" ]] || skip "FFmpeg/FFprobe are required for synthetic frame fixtures"
	local colors=(red green blue yellow magenta cyan white)
	local filter="color=black:size=96x48:rate=1:duration=7"
	local index
	for index in 0 1 2 3 4 5 6; do
		filter+=",drawbox=x=0:y=0:w=iw:h=ih:color=${colors[$index]}:t=fill:enable='eq(n,${index})'"
	done
	filter+=",setsar=${1:-1}"
	CLIP="${WORK_DIR}/synthetic clip.mkv"
	"$REAL_FFMPEG" -hide_banner -loglevel error -nostdin -f lavfi -i "$filter" \
		-c:v ffv1 -pix_fmt bgr0 -threads 1 -y "$CLIP"
}

# @description Read one decoded RGB pixel for observable ordering and padding checks.
# @arg $1 string Image path.
# @arg $2 integer X coordinate.
# @arg $3 integer Y coordinate.
# @stdout Three decimal color channels.
image_pixel() {
	"$REAL_FFMPEG" -hide_banner -loglevel error -nostdin -i "$1" \
		-vf "crop=1:1:${2}:${3},format=rgb24" -frames:v 1 -threads 1 -f rawvideo - |
		od -An -tu1 | awk '{$1=$1; print}'
}

@test "extract-frames contact sheet is opt-in and preserves numbered samples and aliases" {
	make_synthetic_clip
	run_bin extract-frames --quiet --frames 5 --output "${WORK_DIR}/frames" "$CLIP"
	assert_success
	[[ ! -e "${WORK_DIR}/frames/contact-sheet.png" ]]
	[[ $(find "${WORK_DIR}/frames" -name 'frame-*.png' | wc -l | tr -d ' ') == 5 ]]
	cmp "${WORK_DIR}/frames/first.png" "${WORK_DIR}/frames/frame-001.png"
	cmp "${WORK_DIR}/frames/last.png" "${WORK_DIR}/frames/frame-005.png"
}

@test "extract-frames contact sheet preserves sample order aspect ratio and a partial black row" {
	make_synthetic_clip
	run_bin extract-frames --quiet --frames 5 --contact-sheet --sheet-columns 3 \
		--sheet-tile 80x80 --output "${WORK_DIR}/frames" "$CLIP"
	assert_success
	local sheet="${WORK_DIR}/frames/contact-sheet.png"
	[[ $("$REAL_FFPROBE" -v error -select_streams v:0 -show_entries stream=width,height -of csv=p=0:s=x "$sheet") == 240x160 ]]
	local index x y numbered
	for index in 0 1 2 3 4; do
		x=$(((index % 3) * 80 + 40))
		y=$(((index / 3) * 80 + 40))
		printf -v numbered '%s/frames/frame-%03d.png' "$WORK_DIR" "$((index + 1))"
		[[ $(image_pixel "$sheet" "$x" "$y") == "$(image_pixel "$numbered" 48 24)" ]]
	done
	[[ $(image_pixel "$sheet" 200 120) == "0 0 0" ]]
	[[ $(image_pixel "$sheet" 40 5) == "0 0 0" ]]
	[[ $(image_pixel "$sheet" 40 75) == "0 0 0" ]]
	[[ $(image_pixel "$sheet" 40 40) != "0 0 0" ]]
}

@test "extract-frames contact sheet preserves non-square-pixel display aspect ratio" {
	make_synthetic_clip 2
	run_bin extract-frames --quiet --frames 2 --contact-sheet --sheet-columns 2 \
		--sheet-tile 80x80 --output "${WORK_DIR}/frames" "$CLIP"
	assert_success
	local sheet="${WORK_DIR}/frames/contact-sheet.png"
	# 96x48 with SAR2 has DAR4: the rendered content is 80x20 with 30px vertical pads.
	[[ $(image_pixel "$sheet" 40 25) == "0 0 0" ]]
	[[ $(image_pixel "$sheet" 40 35) != "0 0 0" ]]
	[[ $(image_pixel "$sheet" 40 55) == "0 0 0" ]]
}

@test "extract-frames contact sheet uses defaults and supports all frames in a single column" {
	make_synthetic_clip
	run_bin extract-frames --quiet --contact-sheet --output "${WORK_DIR}/default" "$CLIP"
	assert_success
	[[ $("$REAL_FFPROBE" -v error -select_streams v:0 -show_entries stream=width,height -of csv=p=0:s=x "${WORK_DIR}/default/contact-sheet.png") == 1280x360 ]]
	run_bin extract-frames --quiet --all --contact-sheet --sheet-columns 1 --sheet-tile 24x12 \
		--output "${WORK_DIR}/all" "$CLIP"
	assert_success
	[[ $("$REAL_FFPROBE" -v error -select_streams v:0 -show_entries stream=width,height -of csv=p=0:s=x "${WORK_DIR}/all/contact-sheet.png") == 24x84 ]]
	[[ $(find "${WORK_DIR}/all" -name 'frame-*.png' | wc -l | tr -d ' ') == 7 ]]
}

@test "extract-frames validates contact-sheet options before probing or creating output" {
	touch "${WORK_DIR}/input.mkv"
	make_stub ffprobe 99 "must not probe invalid options"
	local value
	for value in 0 33 -1 nope 999999999999999999999999; do
		run_bin extract-frames --contact-sheet --sheet-columns "$value" --output "${WORK_DIR}/frames" "${WORK_DIR}/input.mkv"
		[[ "$status" == 2 ]]
		assert_output_contains "--sheet-columns"
	done
	for value in 0x80 80x0 2049x80 80x2049 80X80 1x1x1 99999999999999999999x80; do
		run_bin extract-frames --contact-sheet --sheet-tile "$value" --output "${WORK_DIR}/frames" "${WORK_DIR}/input.mkv"
		[[ "$status" == 2 ]]
		assert_output_contains "--sheet-tile"
	done
	run_bin extract-frames --sheet-columns 3 "${WORK_DIR}/input.mkv"
	[[ "$status" == 2 ]]
	assert_output_contains "require --contact-sheet"
	run_bin extract-frames --contact-sheet --sheet-tile
	[[ "$status" == 2 ]]
	assert_output_contains "requires a value"
	[[ ! -e "${WORK_DIR}/frames" ]]
}

@test "extract-frames bounds sheet dimensions and total pixels before writing even with all frames" {
	touch "${WORK_DIR}/input.mkv"
	# Geometry refusal needs no media renderer, including on hosts without FFmpeg.
	make_recording_stub ffmpeg 99 "must not render invalid geometry"
	make_stub ffprobe 0 "7"
	run_bin extract-frames --contact-sheet --sheet-columns 32 --sheet-tile 1024x80 \
		--output "${WORK_DIR}/frames" "${WORK_DIR}/input.mkv"
	[[ "$status" == 2 ]]
	assert_output_contains "pixels per side"
	make_stub ffprobe 0 "17"
	run_bin extract-frames --all --contact-sheet --sheet-columns 16 --sheet-tile 1024x1024 \
		--output "${WORK_DIR}/frames" "${WORK_DIR}/input.mkv"
	[[ "$status" == 2 ]]
	assert_output_contains "16777216 pixels"
	make_stub ffprobe 0 "1000000000"
	run_bin extract-frames --dry-run --all --contact-sheet --sheet-tile 1x1 \
		--output "${WORK_DIR}/frames" "${WORK_DIR}/input.mkv"
	[[ "$status" == 2 ]]
	assert_output_contains "pixels per side"
	[[ $(recording_stub_calls ffmpeg) == 0 ]]
	[[ ! -e "${WORK_DIR}/frames" ]]
}

@test "extract-frames contact-sheet dry run reports geometry without invoking FFmpeg or writing" {
	touch "${WORK_DIR}/input.mkv"
	make_stub ffprobe 0 "7"
	make_recording_stub ffmpeg 99 "must not render a dry run"
	run_bin extract-frames --dry-run --frames 5 --contact-sheet --sheet-columns 3 --sheet-tile 80x80 \
		--output "${WORK_DIR}/frames" "${WORK_DIR}/input.mkv"
	assert_success
	assert_output_contains "Decoded-frame indices: 0,2,3,5,6"
	assert_output_contains "Contact sheet: 3x2 tiles, 80x80 each, 240x160 pixels"
	[[ $(recording_stub_calls ffmpeg) == 0 ]]
	[[ ! -e "${WORK_DIR}/frames" ]]
}

@test "extract-frames refuses overwrite and preserves existing output when sheet rendering fails" {
	make_synthetic_clip
	mkdir "${WORK_DIR}/frames"
	printf 'previous output\n' >"${WORK_DIR}/frames/keep.txt"
	cp "$CLIP" "${WORK_DIR}/source-before.mkv"
	run_bin extract-frames --quiet --contact-sheet --output "${WORK_DIR}/frames" "$CLIP"
	[[ "$status" == 3 ]]
	cat >"${BIN_STUB_DIR}/ffmpeg" <<'SH'
#!/usr/bin/env bash
for argument in "$@"; do
  [[ "$argument" != *tile=* ]] || exit 9
done
exec "$FRAME_TEST_FFMPEG" "$@"
SH
	chmod 0755 "${BIN_STUB_DIR}/ffmpeg"
	run_bin_with_env extract-frames "FRAME_TEST_FFMPEG=$REAL_FFMPEG" -- --quiet --force --contact-sheet \
		--output "${WORK_DIR}/frames" "$CLIP"
	[[ "$status" == 5 ]]
	assert_output_contains "contact-sheet generation failed"
	[[ $(cat "${WORK_DIR}/frames/keep.txt") == "previous output" ]]
	[[ ! -e "${WORK_DIR}/frames/contact-sheet.png" ]]
	[[ -z $(find "$WORK_DIR" -name '.frames.tmp.*' -print) ]]
	cmp "$CLIP" "${WORK_DIR}/source-before.mkv"
}

@test "extract-frames restores old output if publishing a completed contact sheet fails" {
	make_synthetic_clip
	mkdir "${WORK_DIR}/frames"
	printf 'previous output\n' >"${WORK_DIR}/frames/keep.txt"
	local real_mv
	real_mv="$(command -v mv)"
	cat >"${BIN_STUB_DIR}/mv" <<'SH'
#!/usr/bin/env bash
[[ "$1" != *'.frames.tmp.'* ]] || exit 9
exec "$FRAME_TEST_MV" "$@"
SH
	chmod 0755 "${BIN_STUB_DIR}/mv"
	run_bin_with_env extract-frames "FRAME_TEST_MV=$real_mv" -- --quiet --force --contact-sheet \
		--output "${WORK_DIR}/frames" "$CLIP"
	[[ "$status" == 6 ]]
	assert_output_contains "could not publish completed frames"
	[[ $(cat "${WORK_DIR}/frames/keep.txt") == "previous output" ]]
	[[ -z $(find "$WORK_DIR" \( -name '.frames.tmp.*' -o -name '.frames.backup.*' \) -print) ]]
	[[ -f "$CLIP" ]]
}

@test "extract-frames publishes a successful forced contact-sheet replacement and removes staging" {
	make_synthetic_clip
	mkdir "${WORK_DIR}/frames"
	printf 'previous output\n' >"${WORK_DIR}/frames/keep.txt"
	run_bin extract-frames --quiet --force --frames 5 --contact-sheet --output "${WORK_DIR}/frames" "$CLIP"
	assert_success
	[[ -s "${WORK_DIR}/frames/contact-sheet.png" ]]
	[[ ! -e "${WORK_DIR}/frames/keep.txt" ]]
	[[ -z $(find "$WORK_DIR" \( -name '.frames.tmp.*' -o -name '.frames.backup.*' \) -print) ]]
}
