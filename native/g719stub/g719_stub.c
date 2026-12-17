/* libg719_decode.dll stand-in for the GMODHearts player kit. MIT, part of GMODHearts (LICENSE).
 *
 * vgmstream-cli.exe r2117 does not start without a libg719_decode.dll (it imports these four functions by number), but the
 * original library has no published licence. GMODHearts never decodes G.719, so every function here only reports failure:
 * g719_init gives no decoder, and vgmstream then refuses a G.719 file instead of playing it. No code of the original is used.
 * Build: tools\Build-G719Stub.ps1. Not for use as a decoder.
 */
void *g719_init(int frame_bytes) { (void)frame_bytes; return 0; }
int g719_decode_frame(void *handle, void *code, void *samples) { (void)handle; (void)code; (void)samples; return -1; }
void g719_reset(void *handle) { (void)handle; }
void g719_free(void *handle) { (void)handle; }
