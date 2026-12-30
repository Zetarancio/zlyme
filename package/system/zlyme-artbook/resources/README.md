# Art Book mask

`system-art-mask.svg` is the mask from Art Book Next, commit `d772d07109701d9bd7c9fda305bfef6601105ab8`, file `resources/artwork-masks/system-art-mask.svg`. Anthony Caccese. License CC BY-NC-SA 2.0, the same statement as the rest of that theme. The viewBox is 453×1080. The path data is the upstream file, unchanged.

`system-art-alpha.png` is the alpha channel of a standard 454×1080 Art Book strip, with 122,128 fully transparent pixels and 2,290 partially transparent pixels. It is not a render of the SVG. An SVG rasterizer does not produce the same edge pixels.

The two agree on the parallelogram: upper left near x=112, upper right near x=452, lower left at x=0, lower right near x=340.

Nothing in the build reads these two files. They are the reference for a system picture that the upstream archive does not have. The upstream system-art library is not stored here.
