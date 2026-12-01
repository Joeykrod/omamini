# Omarchy Lite: ensure bundled baseline binaries win over mise shims.
# mise shims can resolve opencode to an AVX or node-managed build; keep
# /usr/local/bin ahead so the bundled pre-AVX binary is used offline.
case ":$PATH:" in
  *:/usr/local/bin:*) ;;
  *) export PATH="/usr/local/bin${PATH:+:$PATH}" ;;
esac
