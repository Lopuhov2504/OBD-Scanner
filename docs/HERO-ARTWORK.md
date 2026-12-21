# Main screen artwork
The home hero uses the existing GrandCherokeeHero asset at native proportions and high-quality interpolation, with a blurred background fill to avoid clipping the vehicle on different iPhone screens. Remote vehicle image requests use a larger thumbnail width (1800 px, subject to source availability).

The original supplied design reference apex_2.webp contains a higher-resolution crop (944 × 964 pixels) of the same night bridge and vehicle. Replace Assets.xcassets/GrandCherokeeHero.imageset/GrandCherokeeHero.jpg with that prepared crop to upgrade the embedded asset. The binary replacement is separate from this rendering commit; no new high-resolution binary is claimed until it is committed. A fresh device build is required after replacing the asset.
