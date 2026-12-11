# Swift Audio

<img src="assets/swift-audio.png" alt="Tux wearing silver AirPods Max with the Swift bird on the earcup, on a rounded blue tile" width="144">

Swift Audio is a Swift audio preset designer for Linux. Its Adwaita desktop app and command-line tool share one generator for self-contained EasyEffects output presets. Each JSON file contains its EQ, stereo, and dynamics settings. Import a preset directly into EasyEffects, or build one for your headphones or room. [Quick start](#quick-start-on-arch-linux-or-cachyos) · [Preset commands](#choosing-a-preset)

Try **Combined Bass** for the finished AirPods Max 2 tuning. It brings together the firmer kick, deep thump, heavier punch and fuller bass body developed in the listening profiles, with the Galaxy S26+ vocals. [Download Combined Bass](<presets/AirPods Max 2 · Combined Bass.json>) · [What is combined](#combined-bass-for-airpods-max-2)

**Tactile** adds a firmer kick pulse and a subtle lift to percussion and plucked-note attacks. [Download Tactile](<presets/AirPods Max 2 · Tactile.json>) · [Tactile settings](#tactile)

Both tunings also have **Universal** versions for uncalibrated stereo headphones and IEMs. [Universal Combined Bass](<presets/Universal · Combined Bass.json>) · [Universal Tactile](<presets/Universal · Tactile.json>) · [Build the saved profiles](#universal-combined-bass-and-tactile)

In EasyEffects 8.2.9 or newer, open **Output → Presets** and import one of these presets for uncalibrated stereo outputs. [Universal Tight Kick with S26+ vocals](<presets/Universal · Tight Kick.json>) · [Atmos Binaural Tight Kick with S26+ vocals](<presets/Universal · Binaural Kick.json>) · [Atmos](<presets/Universal · Atmos.json>) · [Fidelity Surround](<presets/Universal · Fidelity Surround.json>)

### Tight Kick bass

Listen to a kick over a sustained synth bass. Ideally you can feel the weight of the bass note and still pick out the front edge of each drum hit. The native EQ follows the bass contour of the Tight Kick reference. Its minimum-phase filters have their own timing, so drum attacks can differ from the former phase-aligned impulse. Headphone Tight Kick presets shape the low end with fixed EQ during playback. Universal and AirPods Max 2 default to limiter-free playback. The laptop preset puts the punch around 125–150 Hz, where small speakers have a better chance of reproducing it.

### Galaxy S26+ Vocals

On a track with a centered lead vocal and wide guitars, listen for how easily you can follow the words when the guitars come in. Inspired by the Galaxy S26+ speaker response, Swift Audio gives the center a gentle lift around 1.25 and 2.3 kHz and eases back around 4.2 kHz. The adjustment follows whatever the left and right channels have in common, so a centered snare gets some of that shaping too. [S26+ speaker measurements](https://www.notebookcheck.net/Will-the-Exynos-2600-save-the-unwanted-flagship-Samsung-Galaxy-S26-review.1272005.0.html#c15994743)

For the vocals on their own, import **Universal · Galaxy Vocals** into the EasyEffects **Output** presets. It uses three Mid-Side Equalizer bands and an 8.2 dB input trim. The full Universal Tight Kick preset includes the blended Atmos, Apple, Sonic, KEF, GSX, and DTS tonal curves. [Vocal-only EQ preset](<presets/Universal · Galaxy Vocals.json>) · [Voicing measurements](THIRD_PARTY.md#voicing-curves)

### Spatial audio on headphones

**Fidelity Surround** and **Atmos** use the selected room and headphone measurements during generation. Swift Audio fits native EQ to the center and side response and uses crossfeed where the measurement shows sound arriving at the opposite ear. For room-enabled presets, fixed reflections approximate the early ambience. The original ear-specific impulse timing, diffuse decay, and individual overhead source positions cannot be reproduced exactly by these controls. [ASH Listening Set](https://github.com/ShanonPearce/ASH-Listening-Set)

**Tight Kick** keeps the room ambience in the recording. **Atmos** defaults to dry playback. For a game or player that already renders binaural audio, `--binaural` preserves the two ear channels. Match listening levels when comparing presets.

## Quick start on Arch Linux or CachyOS

Run `swift --version` to check that you have Swift 6.3 or newer. If you need to install or update the toolchain, use the AUR package. [swift-bin on the AUR](https://aur.archlinux.org/packages/swift-bin)

```bash
yay -S swift-bin
swift --version
```

Install the build tools and desktop libraries. Pacman installs MiniStream as a dependency of libadwaita.

```bash
sudo pacman -S --needed base-devel git curl pkgconf libadwaita gtksourceview5
```

For playback with native EasyEffects, install EasyEffects 8.2.9 or newer and the LSP and Calf LV2 plugins. An existing PipeWire desktop can use its current audio setup. [Optional CUDA setup](#cuda-and-processing-rate)

```bash
sudo pacman -S --needed easyeffects lsp-plugins-lv2 calf
```

Build Swift Audio and launch the desktop app. The first build downloads the pinned Swift Adwaita binding.

```bash
git clone https://github.com/novesce/swift-audio.git
cd swift-audio
make build
.build/release/swift-audio-gui
```

In **Swift Audio**, select a preset in the library. **Install** adds it to EasyEffects. **Apply** also loads it for listening. Use **Designer** to generate a headphone or speaker preset. For a command-line build of Universal Tight Kick, run:

```bash
.build/release/swift-audio --tight-kick --universal
```

To add Swift Audio to your application menu and install both commands for your account:

```bash
make install PREFIX="$HOME/.local"
export PATH="$HOME/.local/bin:$PATH"
```

Add the PATH line to your shell startup file if your distribution doesn't already include that directory. New audio setups need PipeWire audio, a session manager such as WirePlumber, and the PulseAudio compatibility server for PulseAudio applications. [Arch PipeWire guide](https://wiki.archlinux.org/title/PipeWire)

Start EasyEffects, open its **Output** presets and select **Universal · Tight Kick**. To load it from a terminal while EasyEffects is running:

```bash
easyeffects -l 'Universal · Tight Kick'
easyeffects -a output
```

To update an older Universal preset, rerun the generator and reload the preset. If playback clicks or goes silent, try the vocal EQ preset above with the same track. If the issue persists with EasyEffects bypassed, check the output device and its PipeWire stream.

Choose your physical headphones or speakers as the system output. Play a song and check that the app appears in the EasyEffects output player list. `wpctl status` shows the devices and streams. To reuse a preset on reconnect, associate it with the device and port in EasyEffects' preset autoload settings. Enable EasyEffects at login if you want it processing from the start of each session.

For Bluetooth headphones, systems that still need Bluetooth support can install and start BlueZ. Pair the device and select its stereo playback profile in your desktop sound settings.

```bash
sudo pacman -S --needed bluez bluez-utils
sudo systemctl enable --now bluetooth.service
```

### Optional Arch package

To install the `swift-audio` command with pacman, build the included VCS package as your normal user. From the root of the clone:

```bash
sudo pacman -S --needed base-devel
(cd packaging/arch && makepkg -si)
swift-audio --tight-kick --universal
```

The package builds from the GitHub repository. It includes the reference filters, both Arctis Nova Pro Wireless correction files, data credits, and license texts. The bundled presets appear under **Output → Community Presets** in EasyEffects 8.2.9 or newer.

## Choosing a preset

Bundled presets use a device and a tuning name, such as **AirPods Max 2 · Tactile**. Run `swift-audio list` to see the available names. In the terminal you can also type a plain hyphen, as in `swift-audio apply "AirPods Max 2 - Tactile"`. These commands install a preset and load it for listening:

```bash
swift-audio install "AirPods Max 2 · Tactile"
swift-audio apply "AirPods Max 2 · Tactile"
```

`install` and `apply` also accept the previous full names for bundled presets. Existing EasyEffects presets and device autoload rules can keep using their original names. To move a device to a short name, install that preset and select it in EasyEffects’ autoload settings.

The commands below generate presets. From a source checkout, use `.build/release/swift-audio` after running `make build`.

| Output or mix | Command |
| --- | --- |
| AirPods Max 2 · Tight Kick | `swift-audio --tight-kick --hp "AirPods Max 2"` |
| Universal · Combined Bass | `swift-audio --tight-kick --universal --bass-profile combined` |
| Universal · Tactile | `swift-audio --tight-kick --universal --bass-profile tactile` |
| Original AirPods Max with Tight Kick and Galaxy S26+ Vocals | `swift-audio --tight-kick --galaxy-s26-plus` |
| Universal · Binaural Kick | `swift-audio --tight-kick --universal --binaural` |
| Atmos Binaural Tight Kick tuned for a measured headphone | `swift-audio --tight-kick --binaural --hp "Sennheiser HD 600"` |
| Uncalibrated stereo headphones, IEMs, or unfamiliar output | `swift-audio --tight-kick --universal` |
| Universal Tight Kick with a final limiter | `swift-audio --tight-kick --universal --limiter` |
| Laptop speakers | `swift-audio --tight-kick --speakers laptop` |
| Full-range desktop speakers | `swift-audio --tight-kick --speakers desktop` |
| Laptop Speakers · Tactile Spatial | `swift-audio --tight-kick --speakers laptop --bass-profile tactile-spatial` |
| Desktop Speakers · Tactile Spatial | `swift-audio --tight-kick --speakers desktop --bass-profile tactile-spatial` |
| A measured headphone, such as Sennheiser HD600 | `swift-audio --tight-kick --hp hd600` |
| SteelSeries Arctis Nova Pro Wireless | `swift-audio --tight-kick --hp "Arctis Nova Pro Wireless"` |
| Arctis Nova Pro Wireless with the bundled Bass voicing | `swift-audio --tight-kick --hp "Arctis Nova Pro Wireless" --eq "Arctis Nova Pro Wireless Bass.txt"` |
| A local AutoEQ, Equalizer APO, or REW correction | `swift-audio --tight-kick --eq my-headphones.txt` |
| Stereo music with virtual room and surround cues | `swift-audio --surround` |
| Stereo Atmos-style tuning based on R32 measurements | `swift-audio --atmos` |
| An existing binaural mix with independent ear channels | `swift-audio --binaural` |

The AirPods Max 2 preset uses the project's saved AirPods Max calibration and S26+ vocal EQ. Add `--limiter` to the Max 2 command to generate a separate peak-limited preset. [Import the AirPods Max 2 preset](<presets/AirPods Max 2 · Tight Kick.json>)

### Android export for RootlessJamesDSP

In Swift Audio’s **Presets** tab, select your collection and preset, then choose **Export Android…**. Save the `.tar` file and transfer it to your phone. You can also export from the CLI:

```bash
swift-audio export-android "AirPods Max 2 · Combined Bass" --out ~/Downloads/SwiftAudio
swift-audio export-android "AirPods Max 2 · Tactile" --out ~/Downloads/SwiftAudio
swift-audio export-android "Universal · Tactile" --out ~/Downloads/SwiftAudio
swift-audio export-android "AirPods Max 2 · Tactile Spatial" --out ~/Downloads/SwiftAudio
swift-audio export-android "Universal · Tactile Spatial" --out ~/Downloads/SwiftAudio
swift-audio export-android "Tactile Spatial · Samsung Kick" --out ~/Downloads/SwiftAudio
swift-audio export-android "Universal · Galaxy Vocals" --out ~/Downloads/SwiftAudio
```

**Combined Bass already includes the Galaxy vocal tuning.** Choose its AirPods Max 2 version when using those headphones. **Universal · Galaxy Vocals** exports the lighter vocal adjustment on its own. **Universal · Combined Bass** and **Tactile** can also be exported. To export a customized or newly generated preset, pass its EasyEffects JSON path in place of the preset name.

On Android, install and set up RootlessJamesDSP with its required Shizuku or ADB permissions. Open its **Presets** menu, import the `.tar` file, and load that preset. The archive includes the generated Liveprog script and enables it automatically. Import the complete archive to install the EQ and its output settings together. Loading it replaces the previous JamesDSP effect settings. [RootlessJamesDSP installation and app compatibility](https://github.com/timschneeb/RootlessJamesDSP#readme)

The exporter carries over the native IIR EQ bands, input and output gains, and separate mid/side processing used for bass and centered vocals. The script computes its filters at the Android stream’s sample rate. It disables JamesDSP’s additional bass boost, widening, reverb, and other effects so they do not add to the exported tuning.

Both **Tactile Spatial** exports embed the same stereo difference impulse response used on Linux. The Liveprog script applies it after the Tactile EQ and bass peak controller, using JamesDSP’s native FIR routine. Centered vocals and bass pass directly through the spatial stage. At 48 kHz the original coefficients are used. At other rates the script resamples them once at load time to preserve gain and timing. Each archive is self-contained.

**Tactile Spatial · Samsung Kick** is an Android export based on AirPods Max 2 · Tactile Spatial. A short stereo-linked gain window uses 2 ms of lookahead at 48 kHz to bring kick transients closer to the Linux preset. The bass EQ, Galaxy vocal tuning and spatial filter carry over from the base preset. JamesDSP keeps a −1.5 dBFS safety ceiling with a 1.5 ms release. Set the headphone volume on the phone as usual.

JamesDSP supplies a stereo-linked output limiter using the exported ceiling and release setting. Its peak response differs from EasyEffects’ oversampled lookahead limiter, so the final sound and loudness can differ when limiting is active. Presets without an enabled limiter receive a −1 dBFS sample-peak ceiling. The exporter supports native IIR EQ, Tactile bass peak control, the bundled spatial filter, a compatible stereo-linked limiter and level metering. It reports an error for active effects it cannot preserve, including other convolvers, crossfeed, delay and loudness processing.

AirPods Max 2 · Tactile was loaded and listening-checked on a Samsung Android phone using YouTube Music and the same headphones used on Linux. Its exported script was also compared offline with the actual LSP mid/side EQ plugin at 44.1 and 48 kHz. The maximum magnitude-response difference across 20 Hz–20 kHz was under 0.03 dB before limiting, for both centered and side-only test signals. The script uses state-variable filters to retain low-frequency precision in JamesDSP’s floating-point script engine. These checks cover the EQ stage. Limiting, phone audio effects, playback volume, and app compatibility can affect the complete listening result.

RootlessJamesDSP adds audio latency and can only process apps that permit internal audio capture. Its project lists standard Spotify as unsupported without modifying that app. [RootlessJamesDSP limitations](https://github.com/timschneeb/RootlessJamesDSP#limitations)

The archive uses RootlessJamesDSP’s version 3 preset format, with SharedPreferences XML and an embedded `liveprog` entry. The exporter generates a fresh script filename on every export so importing an updated tuning installs the full updated script. [Upstream preset importer](https://github.com/timschneeb/RootlessJamesDSP/blob/adf8180cbb62b7dc9c84387f425b07c98ec1d3a0/app/src/main/java/me/timschneeberger/rootlessjamesdsp/model/preset/Preset.kt)

### Combined Bass for AirPods Max 2

**Combined Bass** consolidates the cumulative Thick Bass tuning into one standalone preset. It carries the bass changes developed through the Hard Kick, Solid Bass and Bass Impact listening sessions, together with the Galaxy vocal EQ.

| Contribution | What it adds |
| --- | --- |
| Hard Kick | Smoother bass corrections with less lingering filter energy after the drum hit. |
| Solid Bass | A deeper thump around 55–80 Hz with the upper-bass shoulder controlled. |
| Bass Impact | More weight and punch through the 55–100 Hz region. |
| Thick Bass | Body around 100–160 Hz and a small cut near 245 Hz to control warmth. |
| Playback gain and peak control | The latest listening gain adjustment and a stereo-linked, 4× oversampled peak limiter. |

Import the [Combined Bass JSON](<presets/AirPods Max 2 · Combined Bass.json>) into EasyEffects **Output → Presets**, then select it. The Arch package includes it in Community Presets.

The EQ uses the shared AirPods Max calibration. The gain was adjusted against unprocessed PipeWire playback on the development setup. Loudness matching was measured on particular passages, and the difference varies with the track and output setup. Strong bass peaks can engage the limiter and reduce the loudest hits.

To load the saved AirPods Max 2 settings from the CLI:

```bash
swift-audio apply "AirPods Max 2 · Combined Bass"
```

For Flatpak, import the JSON in the app or copy it into `~/.var/app/com.github.wwmm.easyeffects/data/easyeffects/output/`. Select a device association in EasyEffects to load it when the headphones reconnect. The `swift-audio --tight-kick --hp "AirPods Max 2"` command generates the base preset. Add `--bass-profile combined` or `--bass-profile tactile` to export the corresponding saved listening profile.

### Tactile

This variation builds on Combined Bass with three broad EQ adjustments applied equally to the mid and side channels. A 1.1 dB bell at 105 Hz adds a little more kick impact, a 0.55 dB cut at 270 Hz eases low-mid thickness, and a 0.55 dB lift at 3.3 kHz emphasizes attack detail. Listen to plucked bass, snare hits and percussion. Vocal consonants can sound slightly crisper too.

The vocal-clarity adjustment adds a 1.82 dB lift around 687 Hz for vocal body, a 2.07 dB lift around 2.65 kHz for articulation, and a 1.12 dB lift around 4.1 kHz for texture in the mid channel. A shared 2.11 dB shelf around 6.55 kHz restores fine detail against the preset’s existing treble roll-off. The deep-bass and kick filter settings carry over from Tactile. These changes are included in both AirPods Max 2 and Universal Tactile, including Android exports. The amount of vocal separation depends on the recording and headphone response.

This clarity adjustment was selected offline using an FP64 CUDA search on an RTX 5050 Laptop GPU. It evaluated 32,768 candidate tunings at 512 frequency points and all six supported design rates, fitting explicit vocal-body and articulation targets. Constraints limited the bass response change to 0.12 dB, the added bass group delay to 0.2 ms, and the vocal-presence lift to 3.5 dB. The selected tuning changed the modeled response from 20–125 Hz by less than 0.05 dB and added less than 0.07 ms of bass group delay. The selected filters are saved in the presets. Normal playback runs the native EQ on the CPU, and Android uses the exported Liveprog implementation. These numerical constraints support consistency and preserve the existing bass balance. Listening determines whether the vocal tuning suits a particular recording and listener.

Tactile also includes a device-specific treble restoration EQ to address dull consonants and softened “sss” sounds. Its target is a flat transfer response from 6–16 kHz at the 48 kHz design rate, referenced to unprocessed PipeWire before the final limiter. CUDA evaluated the existing transfer at 32,769 frequency points and generated the minimum-phase correction with FP64 cuFFT. The result is fitted to six native EQ bands. The AirPods and Universal corrections account for their different complete EQ chains. Restoration fades in above 4.2 kHz and holds above 16 kHz, retaining the existing ultrasonic roll-off. Its added response change below 125 Hz is under 0.01 dB. The final limiter and playback volume still affect the comparison with unprocessed audio.

Tactile keeps its bass EQ and playback gain, with separate bass peak control ahead of the final limiter. A stereo-linked Modern multiband compressor applies a dynamic low shelf below 200 Hz. The upper band is uncompressed, and the shelf has unity response when no reduction is needed. Bass peaks above −2.5 dBFS trigger a 20:1 ratio with a 0.3 ms attack, 25 ms release, 1 dB knee and 2 ms lookahead. The final 4× oversampled limiter retains its ceiling and uses a shorter 10 ms release to reduce lingering dips in vocals and treble. Extreme combined peaks can still engage that safety limiter.

Both Tactile versions also fill part of the lower midrange dip with a small lift around 425 Hz. AirPods Max 2 gets a subtle lift around 5.3 kHz. Universal gets a little more around 4.6 kHz, where its existing curve has a deeper dip. An FP64 CUDA search compared 45,056 combinations per preset across six sample rates. The added EQ changes the modeled response below 160 Hz by less than 0.1 dB and the 1–3 kHz vocal range by less than 0.15 dB. Treble from 6–16 kHz remains within 0.8 dB of the stock reference at 48 kHz before the final limiter.

An offline search tested 252 settings through the actual LSP plugins, using FP64 CUDA FFT analysis of an 80 Hz burst mixed with steady 1.5 kHz and 8.1 kHz tones. Across the four tested bass levels, the largest vocal dip fell from 7.49 dB to 0.98 dB, and the largest treble dip from 5.79 dB to 0.73 dB. Bass at the test frequency stayed within 1.15 dB of the previous limiter's output. This synthetic test measures pumping, and does not guarantee the same result on every recording. Both Tactile versions include the controller. Android exports implement the bass dynamics in Liveprog before JamesDSP's final limiter, whose behavior differs from LSP.

Import the [Tactile JSON](<presets/AirPods Max 2 · Tactile.json>) in EasyEffects, or load it from the CLI:

```bash
swift-audio apply "AirPods Max 2 · Tactile"
```

**Tactile Spatial** adds a short stereo filter before the final limiter. It applies measured ear-to-ear timing to panned sounds while the added filter cancels for a centered input. Both versions retain Tactile's EQ, playback gain and dynamics settings. Use it with ordinary stereo headphone playback and compare it with Tactile on the same track. If the source already renders binaural audio, use Tactile to preserve those cues.

```bash
swift-audio apply "AirPods Max 2 · Tactile Spatial"
swift-audio apply "Universal · Tactile Spatial"
```

The CLI and GUI install the required impulse response automatically. For a manual EasyEffects import, import [the impulse response](<data/irs/Swift Audio Tactile Spatial.irs>) in the Convolver along with the JSON preset. A CUDA search tested 6,480 filters against KEMAR measurements and EasyEffects kernel resampling at six rates. The selected filter changes the measured stereo difference by less than 0.06 dB from 20–160 Hz, with its strongest cross-ear tap about 0.58 ms after the direct signal at 48 kHz. The cue is intentionally subtle and depends on the stereo mix. EasyEffects runs the short convolution on the CPU. The preset uses fixed stereo cues and has no room tail or head tracking.

**Universal · Binaural Kick** carries the Atmos Binaural tuning over to other stereo headphones and IEMs. During generation, Swift Audio removes the measured AirPods correction from the saved reference, then applies Tight Kick alignment and the S26+ vocal EQ. The standalone preset uses EQ and a level meter. [Import the Universal Atmos Binaural preset](<presets/Universal · Binaural Kick.json>)

For first-generation AirPods Max, `--tight-kick --galaxy-s26-plus` applies the Galaxy S26+ vocal tuning. Running `--tight-kick` alone selects the earlier Galaxy midrange tuning. All spatial modes take stereo PCM input. Any Dolby Atmos object decoding or head tracking happens upstream.

Universal Tight Kick uses only EQ and a level meter by default. Use `--limiter` to generate a separate preset with a final limiter, or `--no-limiter` to label a separate limiter-free variant.

Run `swift-audio --help` for the full CLI. The Universal, AirPods and speaker Tight Kick presets work offline with the bundled data. Measured headphone and room modes fetch the ASH file index and relevant filters on first use, then cache them under `$XDG_CACHE_HOME/ashbuild` or `~/.cache/ashbuild`.

### Tactile Spatial for speakers

**Laptop Speakers · Tactile Spatial** rolls off deep bass with an 84 Hz high-pass and emphasizes the kick around 110–145 Hz. **Desktop Speakers · Tactile Spatial** keeps the deeper bass body around 72 Hz and emphasizes the kick around 125 Hz for full-range stereo speakers. Both use the Tactile bass peak controller and an oversampled limiter for loud peaks. A broad mid/side EQ boost around 2 kHz widens panned sounds while keeping centered sounds centered.

The laptop preset uses Calf Bass Enhancer before the high-pass to add upper harmonics of deep bass notes in a range small speakers can reproduce. Its default playback gain stays near unity. Bass-heavy tracks can sound louder as more of their energy falls in the boosted range.

In Swift Audio, select **Laptop Speakers** or **Desktop Speakers** in the Library to apply the bundled preset. In **Designer**, choose either speaker output and select **Tactile Spatial** to generate it with a custom level trim. Both JSON files import directly into EasyEffects. Install LSP LV2 for both presets and Calf LV2 for the laptop preset. [Laptop preset](<presets/Laptop Speakers · Tactile Spatial.json>) · [Desktop preset](<presets/Desktop Speakers · Tactile Spatial.json>)

```bash
swift-audio apply "Laptop Speakers · Tactile Spatial"
swift-audio apply "Desktop Speakers · Tactile Spatial"
```

### Universal Combined Bass and Tactile

These versions carry the Combined Bass and Tactile controls to uncalibrated stereo headphones and IEMs. They use an additional shared EQ stage to remove the bundled AirPods correction, with its overall level referenced to 500–2000 Hz. The correction is limited to ±6 dB and tapered at the measurement's bandwidth edges. The same correction reaches both ears, preserving the center-versus-side vocal balance.

Generate either profile offline with the CLI:

```bash
swift-audio --tight-kick --universal --bass-profile combined
swift-audio --tight-kick --universal --bass-profile tactile
```

Select **Universal · Tactile** in EasyEffects, or load it from a terminal:

```bash
easyeffects -l "Universal · Tactile"
```

Both profiles include the peak limiter and are available as standalone JSON imports and Arch Community Presets. `--compute cuda` uses CUDA for the Universal correction's offline filter design. `--level -2` lowers the saved listening level by 2 dB. The profiles use the saved 48 kHz design and native EQ during playback. Their bass impact and perceived loudness depend on the recording, headphone response and fit.

### How headphone tuning works

Use `--hp` with a model name to apply a stored headphone measurement. For an unlisted model, `swift-audio --tight-kick --hp "My Headphones" --eq my-headphones.txt` uses your local correction. Omit `--eq` to generate an uncalibrated preset labeled with that model. Use `swift-audio --find-hp "Arctis"` to see available ASH matches. The Arctis Nova Pro Wireless profile combines the wired Nova Pro measurement with the bundled wireless correction. To select the Bass voicing from outside the clone after installing the Arch package, pass `--eq "/usr/share/swift-audio/Arctis Nova Pro Wireless Bass.txt"`.

Swift Audio measures the generated EQ’s strongest bass peak from 20–140 Hz against its median level from 400–1500 Hz. At the design rate, it adds a 125 Hz shelving cut to both channels only when the bass exceeds the target. At default settings, the target is 5 dB above the mids for ordinary headphone playback and 3 dB for Voice. The bundled Arctis Bass voicing adds 2 dB to that allowance, giving its Tight Kick preset a 7 dB target. Headphone fit, ear-pad seal and the driver's bass extension still determine how much bass reaches your ears.

Swift Audio checks EQ headroom at 44.1, 48, 88.2, 96, 176.4 and 192 kHz. Measured SteelSeries Arctis Nova models start at −7 dB input and use extra EQ output attenuation when needed. Other headphone presets choose their input trim from the fitted response. Headphone presets use the calibrated EQ for bass. Game and Voice retain their dedicated dynamics. Presets with a limiter reserve 1 dB at its output for intersample peaks. `--level` adjusts the calibrated level in dB, and positive values use some of the available headroom.

## Other Linux distributions and Flatpak

Use a PipeWire session with WirePlumber and EasyEffects 8.2.9 or newer for the Mid-Side Equalizer. For native EasyEffects, install your distribution's LSP LV2 and Calf LV2 packages. Tight Kick uses LSP effects. Some other Swift Audio presets also use Calf. To build from source, install Swift 6.3 or newer, GNU Make, pkg-config and the GTK4, libadwaita 1.5 or newer, and GtkSourceView 5 development packages. On Debian-family systems the corresponding development packages include `libgtk-4-dev`, `libadwaita-1-dev` and `libgtksourceview-5-dev`. Measured designs use Git and curl for first-time downloads. Run `make build` and launch `.build/release/swift-audio-gui` or `.build/release/swift-audio`.

Alternatively, install EasyEffects from Flathub and launch it once. From the clone, generate the preset into its data directory and select it in the app. [EasyEffects on Flathub](https://flathub.org/apps/com.github.wwmm.easyeffects)

```bash
flatpak install flathub com.github.wwmm.easyeffects
flatpak run com.github.wwmm.easyeffects
```

```bash
swift-audio --tight-kick --universal \
    --ee-dir "$HOME/.var/app/com.github.wwmm.easyeffects/data/easyeffects"
```

Swift Audio detects existing Flatpak data first. If you also use native EasyEffects, target it explicitly with `--ee-dir "${XDG_DATA_HOME:-$HOME/.local/share}/easyeffects"`. To generate files without installing them, pass `--out ./presets`. Import the file from `output/` into EasyEffects. You can copy that JSON alone to another machine with the required plugins.

## CUDA and processing rate

CUDA is optional and accelerates offline filter design on supported NVIDIA GPUs. Swift Audio can build and generate presets on the CPU, and EasyEffects handles playback.

For GPU generation on Arch Linux or CachyOS, use a compatible NVIDIA driver for your kernel and check that `nvidia-smi` from `nvidia-utils` detects your GPU. Then install the `cuda` package, which supplies the CUDA runtime (`libcudart`) and cuFFT (`libcufft`) under `/opt/cuda/lib64`. [Arch CUDA package](https://archlinux.org/packages/extra/x86_64/cuda/) · [NVIDIA driver compatibility](https://docs.nvidia.com/deploy/cuda-compatibility/latest/minor-version-compatibility.html)

```bash
nvidia-smi
sudo pacman -S --needed cuda
```

The default backend, `auto`, falls back to the CPU if CUDA is unavailable. Use `--compute cuda` to require the GPU or `--compute cpu` to select the CPU.

```bash
swift-audio --tight-kick --galaxy-s26-plus --compute cuda
```

From the repository root, run the CUDA test on its own to verify that GPU filter design agrees with the CPU result. XCTest reports a skip if CUDA initialization fails.

```bash
swift test -c release --force-resolved-versions --filter DSPTests/testMinPhaseCUDAIfAvailable
```

Tight Kick fits its EQ at 48 kHz by default. Use `--ir-rate 96000` to optimize the native bands for a 96 kHz graph. The preset plays directly at the graph rate without resampling an external impulse.

## Live spectrogram

Run `swift-audio spectrogram` to view the signal going to the output device. Add `--pre` to inspect the audio entering EasyEffects or `--source NAME.monitor` to select an explicit monitor. The Swift analyzer shows the louder channel in each logarithmic frequency band. The live display uses FFplay and the capture uses `parec` and `pactl`. On Arch, install `ffmpeg` and `libpulse` for this feature.

## Tests and licenses

Run `make test` from a checkout. The tests check the saved bass settings, calibration and headroom, CPU and optional CUDA filter design, spatial routing, spectrogram analysis and preset installation. Tests write to temporary directories.

Swift Audio's Swift code and tests use **GNU GPL version 3 only**. The bundled acoustic data have separate terms, including CC BY-NC-SA 4.0 for the voicing curves and Tight Kick reference impulse. [GPLv3](LICENSE) · [Audio data licenses and attribution](THIRD_PARTY.md)
