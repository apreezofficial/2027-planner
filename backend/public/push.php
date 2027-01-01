<?php
declare(strict_types=1);
if (!defined('PLANNER_BOOTSTRAP')) { http_response_code(404); exit; }

// Web Push without Composer: VAPID (RFC 8292) and aes128gcm encryption (RFC 8291).

const MAX_REMINDERS = 200;
const MAX_DEVICES = 10;
const LATE_LIMIT = 3600; // A reminder more than an hour late is no longer useful.

function unbase64url(mixed $value): string {
    if (!is_string($value) || !preg_match('/^[A-Za-z0-9_-]+={0,2}$/D', $value)) return '';
    return (string)base64_decode(strtr($value, '-_', '+/'));
}
function newPushKey(): OpenSSLAsymmetricKey {
    $key = openssl_pkey_new(['private_key_type' => OPENSSL_KEYTYPE_EC, 'curve_name' => 'prime256v1']);
    if ($key === false) throw new RuntimeException('OpenSSL cannot create a P-256 key');
    return $key;
}
function rawPublicKey(OpenSSLAsymmetricKey $key): string {
    $ec = openssl_pkey_get_details($key)['ec'];
    return "\x04" . str_pad($ec['x'], 32, "\0", STR_PAD_LEFT) . str_pad($ec['y'], 32, "\0", STR_PAD_LEFT);
}
function publicKeyFromRaw(string $raw): OpenSSLAsymmetricKey|false {
    if (strlen($raw) !== 65 || $raw[0] !== "\x04") return false;
    $der = hex2bin('3059301306072a8648ce3d020106082a8648ce3d030107034200') . $raw;
    return openssl_pkey_get_public("-----BEGIN PUBLIC KEY-----\n" . chunk_split(base64_encode($der), 64) . "-----END PUBLIC KEY-----\n");
}
function encryptPush(string $payload, string $devicePublic, string $auth, ?OpenSSLAsymmetricKey $local = null, ?string $salt = null): string {
    $local ??= newPushKey();
    $salt ??= random_bytes(16);
    $device = publicKeyFromRaw($devicePublic);
    $shared = $device === false ? false : openssl_pkey_derive($device, $local);
    if ($shared === false) throw new RuntimeException('Invalid device key');
    $localPublic = rawPublicKey($local);
    $ikm = hash_hkdf('sha256', str_pad($shared, 32, "\0", STR_PAD_LEFT), 32, "WebPush: info\0" . $devicePublic . $localPublic, $auth);
    $key = hash_hkdf('sha256', $ikm, 16, "Content-Encoding: aes128gcm\0", $salt);
    $nonce = hash_hkdf('sha256', $ikm, 12, "Content-Encoding: nonce\0", $salt);
    $sealed = openssl_encrypt($payload . "\x02", 'aes-128-gcm', $key, OPENSSL_RAW_DATA, $nonce, $tag);
    if ($sealed === false) throw new RuntimeException('Encryption failed');
    return $salt . pack('N', 4096) . chr(65) . $localPublic . $sealed . $tag;
}
/** Made once and kept in the private database, so there is nothing to configure. */
function vapidKey(FileDatabase $db): OpenSSLAsymmetricKey {
    $record = $db->update('system', 'vapid', function (?array $saved): array {
        if ($saved) return $saved;
        openssl_pkey_export(newPushKey(), $pem);
        return ['private' => $pem];
    });
    $key = openssl_pkey_get_private($record['private']);
    if ($key === false) throw new RuntimeException('Invalid push key');
    return $key;
}
function vapidHeader(OpenSSLAsymmetricKey $key, string $endpoint): string {
    $url = parse_url($endpoint);
    $audience = $url['scheme'] . '://' . $url['host'] . (isset($url['port']) ? ':' . $url['port'] : '');
    $unsigned = base64url('{"typ":"JWT","alg":"ES256"}') . '.' . base64url(json_encode([
        'aud' => $audience, 'exp' => time() + 43200, 'sub' => config('PLANNER_WEB_URL', 'http://localhost:3000/'),
    ], JSON_UNESCAPED_SLASHES | JSON_THROW_ON_ERROR));
    openssl_sign($unsigned, $der, $key, OPENSSL_ALGO_SHA256);
    // OpenSSL returns DER; a JWT needs the two 32-byte numbers side by side.
    $r = substr($der, 4, ord($der[3]));
    $s = substr($der, 6 + ord($der[3]));
    $fixed = fn(string $n): string => str_pad(ltrim($n, "\0"), 32, "\0", STR_PAD_LEFT);
    return 'vapid t=' . $unsigned . '.' . base64url($fixed($r) . $fixed($s)) . ', k=' . base64url(rawPublicKey($key));
}
/** Only real browser push services, so a saved address can never aim this server elsewhere. */
function pushEndpoint(mixed $url): bool {
    if (!is_string($url) || strlen($url) > 2048) return false;
    if (defined('PLANNER_TEST_UPSTREAM') && str_starts_with($url, PLANNER_TEST_UPSTREAM . '/')) return true;
    $p = parse_url($url);
    if (!is_array($p) || ($p['scheme'] ?? '') !== 'https' || isset($p['user']) || isset($p['port'])) return false;
    return preg_match('/^(fcm\.googleapis\.com|updates\.push\.services\.mozilla\.com|web\.push\.apple\.com|[a-z0-9-]+\.push\.apple\.com|[a-z0-9-]+\.notify\.windows\.com)$/D', $p['host'] ?? '') === 1;
}
/** Returns the push service's status, or 0 when it could not be reached. */
function sendPush(FileDatabase $db, array $device, array $message): int {
    try {
        $body = encryptPush(json_encode($message, JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE | JSON_INVALID_UTF8_SUBSTITUTE | JSON_THROW_ON_ERROR), unbase64url($device['p256dh']), unbase64url($device['auth']));
        $authorization = vapidHeader(vapidKey($db), $device['endpoint']);
    } catch (Throwable) { return 0; }
    $ch = curl_init($device['endpoint']);
    curl_setopt_array($ch, [
        CURLOPT_POST => true, CURLOPT_POSTFIELDS => $body, CURLOPT_RETURNTRANSFER => true,
        CURLOPT_CONNECTTIMEOUT => 5, CURLOPT_TIMEOUT => 10, CURLOPT_FOLLOWLOCATION => false,
        CURLOPT_HTTPHEADER => ['TTL: 3600', 'Urgency: high', 'Content-Encoding: aes128gcm', 'Content-Type: application/octet-stream', 'Authorization: ' . $authorization],
    ]);
    $ok = curl_exec($ch);
    $status = $ok === false ? 0 : curl_getinfo($ch, CURLINFO_HTTP_CODE);
    if ($status === 404 || $status === 410) $db->delete('devices', $device['endpoint']);
    return $status;
}
function delivered(int $status): bool { return $status >= 200 && $status < 300; }

function saveDevice(FileDatabase $db, array $user, array $body): void {
    $endpoint = $body['endpoint'] ?? null;
    if (!pushEndpoint($endpoint) || publicKeyFromRaw(unbase64url($body['p256dh'] ?? null)) === false || strlen(unbase64url($body['auth'] ?? null)) !== 16) {
        respond(422, ['error' => 'Invalid device']);
    }
    $items = $body['reminders'] ?? null;
    if (!is_array($items) || !array_is_list($items) || count($items) > MAX_REMINDERS) respond(422, ['error' => 'Invalid reminders']);
    $clean = [];
    foreach ($items as $item) {
        if (!is_array($item) || !is_string($item['id'] ?? null) || strlen($item['id']) > 200 || !is_int($item['at'] ?? null) ||
            !is_string($item['title'] ?? null) || !is_string($item['body'] ?? null) || !validDate($item['date'] ?? null)) {
            respond(422, ['error' => 'Invalid reminder']);
        }
        $clean[] = ['id' => $item['id'], 'at' => $item['at'], 'title' => mb_substr($item['title'], 0, 200), 'body' => mb_substr($item['body'], 0, 200), 'date' => $item['date']];
    }
    if ($db->read('devices', $endpoint) === null) {
        $mine = array_filter($db->all('devices'), fn($d) => $d['user'] === $user['id']);
        usort($mine, fn($a, $b) => $a['updated'] <=> $b['updated']);
        while (count($mine) >= MAX_DEVICES) $db->delete('devices', array_shift($mine)['endpoint']);
    }
    $db->update('devices', $endpoint, fn() => [
        'user' => $user['id'], 'endpoint' => $endpoint, 'p256dh' => $body['p256dh'], 'auth' => $body['auth'],
        'reminders' => $clean, 'updated' => time(),
    ]);
}
/** Run every minute by cron. Sends what is due to every device of the same account. */
function sendDueReminders(FileDatabase $db): array {
    $now = time();
    $db->write('system', 'cron', ['at' => $now]);
    $due = $devices = [];
    foreach ($db->all('devices') as $device) {
        $devices[$device['user']][] = $device;
        if (!array_filter($device['reminders'], fn($r) => $r['at'] <= $now)) continue;
        // Claimed under a lock before sending, so nothing is ever sent twice.
        $db->update('devices', $device['endpoint'], function (?array $saved) use ($now, &$due): ?array {
            if (!$saved) return null;
            $later = [];
            foreach ($saved['reminders'] as $r) {
                if ($r['at'] > $now) $later[] = $r;
                elseif ($r['at'] > $now - LATE_LIMIT) $due[$saved['user']][$r['id'] . '@' . $r['at']] = $r;
            }
            return ['reminders' => $later] + $saved;
        });
    }
    $sent = $failed = 0;
    foreach ($due as $user => $reminders) foreach ($reminders as $r) foreach ($devices[$user] as $device) {
        $message = ['title' => $r['title'], 'body' => $r['body'], 'tag' => $r['id'], 'date' => $r['date']];
        $status = sendPush($db, $device, $message);
        if ($status === 0 || $status === 429 || $status >= 500) { sleep(1); $status = sendPush($db, $device, $message); }
        delivered($status) ? $sent++ : $failed++;
    }
    return ['sent' => $sent, 'failed' => $failed];
}
