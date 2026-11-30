{
  mkShell,
  bash,
  curl,
  git,
  jq,
  ripgrep,
  pkg-config,
  poppler-utils,
  python3,
  pciutils,
  mesa-demos,
  vulkan-tools,
  vulkan-headers,
  vulkan-loader,
  glslang,
  libdrm,
  spirv-tools,
  strace,
}:
mkShell {
  packages = [
    bash curl git jq ripgrep pkg-config poppler-utils python3 pciutils
    mesa-demos vulkan-tools vulkan-headers vulkan-loader glslang libdrm spirv-tools strace
  ];
}
