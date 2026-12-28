// Icon settings for `svgo`. Keeps the size of the canvas and every animation.
export default {
  multipass: true,
  floatPrecision: 1,
  js2svg: { eol: "lf", finalNewline: true },
  plugins: [
    {
      name: "preset-default",
      params: {
        overrides: {
          collapseGroups: false,
          mergePaths: false,
          removeHiddenElems: false,
          cleanupIds: false,
          convertPathData: { convertToQ: false, makeArcs: false }, // both bend smooth curves
        },
      },
    },
  ],
};
