-- =========================================
-- PRACTICA SQL - DATA WAREHOUSE
-- Base de datos: flights_dw
-- Bootcamp IA
-- Autor: Diana Ospina 
-- Fecha: Marzo 2026
-- =========================================


-- =========================================
-- ENUNCIADO 1
-- Mostrar todos los vuelos = 1209
-- =========================================
SELECT *
FROM flights;
-- ===========================================
-- Mostrar cuantos vuelos distintos hay  = 266 
-- ===========================================
SELECT COUNT(DISTINCT unique_identifier)
FROM flights;
-- ==============================================
-- Cuántos vuelos tienen mas de un registro  =250 
-- ==============================================
SELECT COUNT(*)
FROM (
    SELECT unique_identifier
    FROM flights
    GROUP BY unique_identifier
    HAVING COUNT(*) > 1
) t;

-- =========================================
-- ENUNCIADO 2
--Los registros duplicados corresponden a diferentes actualizaciones del estado del vuelo a lo largo del tiempo. 
--El campo updated-at indica cambio de un registro a otro y se modifica cuando el sistema genera una nueva versión del registro. 
--En muchos casos el sistema genera nuevos snapshots aunque la información del vuelo no haya cambiado.
-- =========================================

SELECT
    unique_identifier,
    updated_at,
    local_actual_departure,
    local_actual_arrival,
    delay_mins,
    arrival_status
FROM flights
WHERE unique_identifier IN (
    SELECT unique_identifier
    FROM flights
    GROUP BY unique_identifier
    HAVING COUNT(*) > 1
    ORDER BY COUNT(*) DESC
    LIMIT 5
)
ORDER BY unique_identifier, updated_at;

-- =========================================
-- ENUNCIADO 3
-- Se encuentra 251 vuelos en los que created_at no es único entre sus registros. 
--Esto indica un problema de calidad del dato, ya que varios snapshots del mismo vuelo comparten el mismo timestamp de creación o presentan valores nulos, 
--lo que dificulta reconstruir correctamente la trazabilidad temporal
--No hay archivos incoherentes donde los de updated_at sea menor que los  de created_at  
-- =========================================
SELECT COUNT(*) AS vuelos_con_created_at_no_unico
FROM (
    SELECT unique_identifier
    FROM flights
    WHERE unique_identifier IS NOT NULL
    GROUP BY unique_identifier
    HAVING COUNT(DISTINCT created_at) < COUNT(*)
) t;

SELECT COUNT(*) AS registros_incoherentes
FROM flights
WHERE created_at IS NOT NULL
  AND updated_at IS NOT NULL
  AND updated_at < created_at;

-- =========================================
-- ENUNCIADO 4
-- Último estado por vuelo
-- Con DISTINCT ON (unique_identifier) creamos una fila por vuelo
-- =========================================
CREATE VIEW last_flight_status AS
SELECT DISTINCT ON (unique_identifier)
    unique_identifier,
    departure_airport,
    arrival_airport,
    airline_code,
    local_departure,
    local_actual_departure,
    local_arrival,
    local_actual_arrival,
    delay_mins,
    arrival_status,
    created_at,
    updated_at
FROM flights
WHERE unique_identifier IS NOT NULL
ORDER BY 
    unique_identifier,
    updated_at DESC NULLS LAST,
    created_at DESC NULLS LAST;
SELECT * FROM last_flight_status;    

-- =========================================
-- ENUNCIADO 5
-- Para reconstruir los campos temporales necesarios para el análisis se utilizan funciones COALESCE 
-- que permiten reemplazar valores nulos por la mejor alternativa disponible
-- =========================================
SELECT
    unique_identifier,
    departure_airport,
    arrival_airport,
    COALESCE(local_departure, created_at) AS effective_local_departure,
    COALESCE(local_actual_departure, local_departure, created_at) AS effective_local_actual_departure
FROM (
    SELECT DISTINCT ON (unique_identifier)
        *
    FROM flights
    WHERE unique_identifier IS NOT NULL
    ORDER BY 
        unique_identifier,
        updated_at DESC NULLS LAST,
        created_at DESC NULLS LAST
) t;

-- =========================================
-- ENUNCIADO 6
-- Estado de los vuelos
-- =========================================
SELECT
    arrival_status,
    COUNT(*) AS total_vuelos
FROM last_flight_status
GROUP BY arrival_status
ORDER BY total_vuelos DESC;

-- =========================================
-- ENUNCIADO 7
-- Número de vuelos por país de salida
-- =========================================
SELECT
    a.country,
    COUNT(*) AS total_vuelos
FROM last_flight_status f
JOIN airports a
    ON f.departure_airport = a.airport_code
GROUP BY a.country
ORDER BY total_vuelos DESC;

-- ================================================================================================================
-- ENUNCIADO 8
-- Delay medio y estado de vuelo por país de salida
-- objetivo de identificar si existen países que pueden presentar problemas operativos en los aeropuertos de salida
-- ================================================================================================================

--=============================================
--verificamos columnas de last_flight_status
--=============================================
SELECT column_name
FROM information_schema.columns
WHERE table_name = 'last_flight_status'
ORDER BY column_name;

-- ===================================================
-- Delay medio por país de salida. USA con mayor delay
-- ===================================================
SELECT
    COALESCE(a.country, 'UNKNOWN') AS country,
    ROUND(AVG(f.delay_mins)::numeric, 2) AS avg_delay_minutes,
    COUNT(*) AS total_flights,
    COUNT(f.delay_mins) AS flights_with_delay_data
FROM last_flight_status f
LEFT JOIN airports a
    ON f.departure_airport = a.airport_code
GROUP BY COALESCE(a.country, 'UNKNOWN')
ORDER BY avg_delay_minutes DESC NULLS LAST, total_flights DESC;

-- ================================================================================
-- ENUNCIADO 9
-- Delay medio por país y por época del año
-- verano e invierno tienen mas retrasos
-- Verano tal vez por el mayor tráfico y depende de los países de mayor preferencia
-- Primavera tiene los retrasos mas bajos
-- ================================================================================

SELECT
    COALESCE(a.country, 'UNKNOWN') AS country,
    CASE
        WHEN EXTRACT(MONTH FROM f.local_departure) IN (12, 1, 2) THEN 'Invierno'
        WHEN EXTRACT(MONTH FROM f.local_departure) IN (3, 4, 5) THEN 'Primavera'
        WHEN EXTRACT(MONTH FROM f.local_departure) IN (6, 7, 8) THEN 'Verano'
        WHEN EXTRACT(MONTH FROM f.local_departure) IN (9, 10, 11) THEN 'Otoño'
    END AS season,
    ROUND(AVG(f.delay_mins)::numeric, 2) AS avg_delay_minutes,
    COUNT(*) AS total_flights,
    COUNT(f.delay_mins) AS flights_with_delay_data
FROM last_flight_status f
LEFT JOIN airports a
    ON f.departure_airport = a.airport_code
WHERE f.local_departure IS NOT NULL
GROUP BY
    COALESCE(a.country, 'UNKNOWN'),
    CASE
        WHEN EXTRACT(MONTH FROM f.local_departure) IN (12, 1, 2) THEN 'Invierno'
        WHEN EXTRACT(MONTH FROM f.local_departure) IN (3, 4, 5) THEN 'Primavera'
        WHEN EXTRACT(MONTH FROM f.local_departure) IN (6, 7, 8) THEN 'Verano'
        WHEN EXTRACT(MONTH FROM f.local_departure) IN (9, 10, 11) THEN 'Otoño'
    END
ORDER BY country, season;

-- ====================================================================================================================================
-- ENUNCIADO 10
-- Frecuencia media de actualizaciones por aeropuerto de salida
-- Los resultados muestran que algunos aeropuertos presentan una mayor frecuencia de actualizaciones por vuelo, 
-- lo que puede indicar un mayor número de cambios en la información operativa o un seguimiento más detallado del estado del vuelo. 
-- En varios casos el país aparece como UNKNOWN debido a que algunos códigos de aeropuerto presentes en los datos de vuelos no existen 
-- en la tabla de referencia airports.
-- ===================================================================================================================================

WITH flight_updates AS (

    SELECT
        unique_identifier,
        departure_airport,
        COUNT(*) AS total_updates
    FROM flights
    GROUP BY
        unique_identifier,
        departure_airport
)

SELECT
    COALESCE(a.country, 'UNKNOWN') AS country,
    fu.departure_airport,
    COUNT(*) AS total_flights,
    ROUND(AVG(fu.total_updates)::numeric, 2) AS avg_updates_per_flight,
    MAX(fu.total_updates) AS max_updates
FROM flight_updates fu

LEFT JOIN airports a
    ON fu.departure_airport = a.airport_code

GROUP BY
    COALESCE(a.country, 'UNKNOWN'),
    fu.departure_airport

ORDER BY country ASC, avg_updates_per_flight DESC;

-- ================================================
-- ENUNCIADO 11.1
-- Crear flag de consistencia del unique_identifier
-- ================================================

SELECT
    unique_identifier,
    airline_code,
    departure_airport,
    arrival_airport,
    local_departure,

    CASE
        WHEN unique_identifier ILIKE '%' || airline_code || '%'
         AND unique_identifier ILIKE '%' || departure_airport || '%'
         AND unique_identifier ILIKE '%' || arrival_airport || '%'
         -- validando que la fecha (YYYY-MM-DD) esté dentro del identificador
         AND unique_identifier ILIKE '%' || TO_CHAR(local_departure, 'YYYY-MM-DD') || '%'
        THEN 1
        ELSE 0
    END AS is_consistent

FROM last_flight_status;

-- ========================================================================================================================================================
-- ENUNCIADO 11.2
-- Conteo de vuelos no consistentes
-- Se verificó la consistencia del campo unique_identifier comparándolo con las columnas del dataset (aerolínea, aeropuertos y fecha). 
-- Sin embargo, el resultado muestra que todos los vuelos aparecen como inconsistentes. Esto sugiere que el formato del identificador no coincide exactamente
-- ==========================================================================================================================================================

WITH consistency_check AS (
    SELECT
        unique_identifier,
        airline_code,
        CASE
            WHEN unique_identifier ILIKE '%' || airline_code || '%'
             AND unique_identifier ILIKE '%' || departure_airport || '%'
             AND unique_identifier ILIKE '%' || arrival_airport || '%'
             AND unique_identifier ILIKE '%' || TO_CHAR(local_departure, 'YYYY-MM-DD') || '%'
            THEN 1
            ELSE 0
        END AS is_consistent
    FROM last_flight_status
)

SELECT
    COUNT(*) AS inconsistent_flights
FROM consistency_check
WHERE is_consistent = 0;
--=========================================
-- revisando columnas de airlines
===========================================
SELECT column_name
FROM information_schema.columns
WHERE table_name = 'airlines'
ORDER BY column_name;

-- =========================================
-- ENUNCIADO 11.3
-- Aerolíneas con vuelos no consistentes
-- Se identificaron los vuelos cuyo unique_identifier no coincide con la información del dataset. 
-- Posteriormente se agruparon por aerolínea utilizando la tabla de referencia airlines
-- =========================================

WITH consistency_check AS (

    SELECT
        unique_identifier,
        airline_code,

        CASE
            WHEN unique_identifier ILIKE '%' || airline_code || '%'
             AND unique_identifier ILIKE '%' || departure_airport || '%'
             AND unique_identifier ILIKE '%' || arrival_airport || '%'
             AND unique_identifier ILIKE '%' || TO_CHAR(local_departure,'YYYY-MM-DD') || '%'
            THEN 1
            ELSE 0
        END AS is_consistent

    FROM last_flight_status
)

SELECT
    a.name AS airline_name,
    COUNT(*) AS inconsistent_flights

FROM consistency_check c

LEFT JOIN airlines a
    ON c.airline_code = a.airline_code

WHERE c.is_consistent = 0

GROUP BY a.name

ORDER BY inconsistent_flights DESC;
