<?php

declare(strict_types=1);

namespace App;

use Throwable;

/**
 * Deliberately tiny front controller. Returning [status, content-type, body]
 * instead of echoing keeps it trivially unit-testable.
 */
final class Router
{
    /** @param callable():Database $dbFactory lazily builds the DB so / and /healthz never depend on MySQL */
    public function __construct(
        private $dbFactory,
        private readonly string $environment = 'dev',
        private readonly string $revision = 'local',
    ) {
    }

    /** @return array{0:int,1:string,2:string} */
    public function dispatch(string $method, string $path): array
    {
        $path = rtrim(parse_url($path, PHP_URL_PATH) ?: '/', '/') ?: '/';

        if ($method !== 'GET' && $method !== 'HEAD') {
            return [405, 'text/plain', 'Method not allowed'];
        }

        return match ($path) {
            '/'         => $this->home(),
            '/healthz'  => [200, 'text/plain', 'ok'],
            '/db'       => $this->db(),
            default     => [404, 'text/plain', 'Not found'],
        };
    }

    private function home(): array
    {
        $env = htmlspecialchars($this->environment, ENT_QUOTES);
        $rev = htmlspecialchars($this->revision, ENT_QUOTES);

        $html = <<<HTML
<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <title>Cloud Run / Nginx / PHP-FPM</title>
  <link rel="stylesheet" href="/static/style.css">
</head>
<body>
  <main>
    <h1>It works.</h1>
    <p>Environment: <code>{$env}</code> &middot; revision: <code>{$rev}</code></p>
    <p>This page is rendered by PHP-FPM. The stylesheet comes from the Cloud Storage bucket through the load balancer.</p>
    <ul>
      <li><a href="/healthz">/healthz</a> - liveness</li>
      <li><a href="/db">/db</a> - round trip to Cloud SQL</li>
    </ul>
  </main>
</body>
</html>
HTML;

        return [200, 'text/html; charset=utf-8', $html];
    }

    private function db(): array
    {
        try {
            $info = ($this->dbFactory)()->ping();

            return [200, 'application/json', json_encode(['status' => 'ok'] + $info, JSON_THROW_ON_ERROR)];
        } catch (Throwable $e) {
            // Full detail goes to stderr (-> Cloud Logging), the client only gets a generic message.
            error_log('DB check failed: ' . $e->getMessage());

            return [503, 'application/json', '{"status":"error","message":"database unavailable"}'];
        }
    }
}
