<?php

declare(strict_types=1);

namespace App;

use PDO;

/**
 * Small wrapper around PDO.
 *
 * On Cloud Run the Cloud SQL instance is mounted as a unix socket in
 * /cloudsql/<connection-name> (set up in terraform/modules/cloud_run), so the app
 * never opens a TCP connection to a public IP.
 * See https://cloud.google.com/sql/docs/mysql/connect-run
 */
final class Database
{
    public function __construct(private readonly PDO $pdo)
    {
    }

    public static function fromEnv(): self
    {
        $socket = getenv('DB_SOCKET') ?: '';
        $name   = getenv('DB_NAME') ?: 'app';

        // No socket set: use plain TCP, which is what docker compose does locally.
        $dsn = $socket !== ''
            ? sprintf('mysql:unix_socket=%s;dbname=%s;charset=utf8mb4', $socket, $name)
            : sprintf('mysql:host=%s;dbname=%s;charset=utf8mb4', getenv('DB_HOST') ?: '127.0.0.1', $name);

        $pdo = new PDO($dsn, (string) getenv('DB_USER'), (string) getenv('DB_PASSWORD'), [
            PDO::ATTR_ERRMODE            => PDO::ERRMODE_EXCEPTION,
            PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
            PDO::ATTR_TIMEOUT            => 3,
        ]);

        return new self($pdo);
    }

    /** @return array{version:string,now:string} */
    public function ping(): array
    {
        $row = $this->pdo->query('SELECT VERSION() AS version, NOW() AS now')->fetch();

        return ['version' => (string) $row['version'], 'now' => (string) $row['now']];
    }
}
