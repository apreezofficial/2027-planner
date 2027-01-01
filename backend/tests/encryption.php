<?php
// The worked example from RFC 8291, appendix A. Run: php backend/tests/encryption.php
define('PLANNER_BOOTSTRAP', true);
require __DIR__ . '/../public/push.php';
$raw = unbase64url('BP4z9KsN6nGRTbVYI_c7VJSPQTBtkgcy27mlmlMoZIIgDll6e3vCYLocInmYWAmS6TlzAC8wEqKK6PBru3jl7A8');
$private = unbase64url('yfWPiYE-n46HLnH0KqZOF1fJJU3MYrct3AELtAQ-oRw');
$der = hex2bin('30770201010420') . $private . hex2bin('a00a06082a8648ce3d030107a144034200') . $raw;
$key = openssl_pkey_get_private("-----BEGIN EC PRIVATE KEY-----\n" . chunk_split(base64_encode($der), 64) . "-----END EC PRIVATE KEY-----\n");
$out = encryptPush(
    'When I grow up, I want to be a watermelon',
    unbase64url('BCVxsr7N_eNgVRqvHtD0zTZsEc6-VV-JvLexhqUzORcxaOzi6-AYWXvTBHm4bjyPjs7Vd8pZGH6SRpkNtoIAiw4'),
    unbase64url('BTBZMqHH6r4Tts7J_aSIgg'), $key, unbase64url('DGv6ra1nlYgDCS1FRnbzlw'),
);
$want = 'DGv6ra1nlYgDCS1FRnbzlwAAEABBBP4z9KsN6nGRTbVYI_c7VJSPQTBtkgcy27mlmlMoZIIgDll6e3vCYLocInmYWAmS6TlzAC8wEqKK6PBru3jl7A_yl95bQpu6cVPTpK4Mqgkf1CXztLVBSt2Ks3oZwbuwXPXLWyouBWLVWGNWQexSgSxsj_Qulcy4a-fN';
$got = rtrim(strtr(base64_encode($out), '+/', '-_'), '=');
echo $got === $want ? "RFC 8291 example matches\n" : "MISMATCH\n$got\n";
exit($got === $want ? 0 : 1);
