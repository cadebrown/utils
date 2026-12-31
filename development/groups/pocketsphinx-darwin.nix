{ lib, pocketsphinx }:
# An empty model declares no counts. The ARPA and binary readers pass
# counts[0] to ngram_model_init even when it will reject order zero.
# Initialize the arrays so the normal validation can report the error.
pocketsphinx.overrideAttrs (old: lib.optionalAttrs (old.version == "5.1.1") {
  postPatch = (old.postPatch or "") + ''
    substituteInPlace src/lm/ngram_model_trie.c \
      --replace-fail 'uint32 counts[NGRAM_MAX_ORDER];' 'uint32 counts[NGRAM_MAX_ORDER] = {0};'
  '';
})
