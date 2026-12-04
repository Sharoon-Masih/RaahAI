CREATE DATABASE raahai CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
SELECT CURRENT_USER();
CREATE USER 'raahai'@'localhost' IDENTIFIED BY 'RaahAi@ApnaNgoSolution';
GRANT ALL PRIVILEGES ON raahai.* TO 'raahai'@'localhost';
FLUSH PRIVILEGES;