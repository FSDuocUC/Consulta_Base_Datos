-- =========================================================================
-- CASO 1: REPORTERÍA DE CLIENTES
-- =========================================================================
SELECT 
    INITCAP(c.pnombre || ' ' || c.appaterno || NVL(' ' || c.apmaterno, '')) AS "Nombre Cliente",
    TO_CHAR(c.numrun, '99G999G999') || '-' || UPPER(c.dvrun) AS "RUT Cliente",
    TO_CHAR(c.fecha_inscripcion, 'MON-YYYY', 'NLS_DATE_LANGUAGE=SPANISH') AS "Fecha Inscripción",
    CASE 
        WHEN c.cod_region IN (1, 2, 3, 4, 15) THEN 'Zona Norte'
        WHEN c.cod_region IN (5, 6, 7, 8, 13, 16) THEN 'Zona Centro'
        WHEN c.cod_region IN (9, 10, 11, 12, 14) THEN 'Zona Sur'
        ELSE 'Sin Clasificar'
    END AS "Zona cliente",
    tcl.nombre_tipo_cliente AS "Tipo cliente",
    COUNT(ttc.nro_transaccion) AS "Transacciones",
    tc.nro_tarjeta AS "Número tarjeta",
    TO_CHAR(tc.cupo_compra, '$99G999G999') AS "Cupo compra",
    TO_CHAR(tc.cupo_disp_compra, '$99G999G999') AS "Cupo disponible",
    CASE 
        WHEN NVL(tc.cupo_compra, 0) = 0 THEN 0
        ELSE ROUND((tc.cupo_disp_compra / tc.cupo_compra) * 100)
    END AS "Disponibilidad %"
FROM cliente c
JOIN tipo_cliente tcl ON c.cod_tipo_cliente = tcl.cod_tipo_cliente
JOIN tarjeta_cliente tc ON c.numrun = tc.numrun
JOIN transaccion_tarjeta_cliente ttc ON tc.nro_tarjeta = ttc.nro_tarjeta
WHERE EXTRACT(YEAR FROM ttc.fecha_transaccion) = EXTRACT(YEAR FROM SYSDATE) - 1
  AND tc.nro_tarjeta IN (
      SELECT nro_tarjeta
      FROM transaccion_tarjeta_cliente
      WHERE EXTRACT(YEAR FROM fecha_transaccion) = EXTRACT(YEAR FROM SYSDATE) - 1
      GROUP BY nro_tarjeta
      HAVING COUNT(nro_transaccion) >= &cant_min_trans
      INTERSECT
      SELECT ttc2.nro_tarjeta
      FROM transaccion_tarjeta_cliente ttc2
      JOIN tipo_transaccion_tarjeta ttt ON ttc2.cod_tptran_tarjeta = ttt.cod_tptran_tarjeta
      WHERE EXTRACT(YEAR FROM ttc2.fecha_transaccion) = EXTRACT(YEAR FROM SYSDATE) - 1
        AND UPPER(ttt.nombre_tptran_tarjeta) IN ('AVANCE EN EFECTIVO', 'SÚPER AVANCE EN EFECTIVO')
  )
GROUP BY 
    c.pnombre,
    c.appaterno,
    c.apmaterno,
    c.numrun,
    c.dvrun,
    c.fecha_inscripcion,
    c.cod_region,
    tcl.nombre_tipo_cliente,
    tc.nro_tarjeta,
    tc.cupo_compra,
    tc.cupo_disp_compra
ORDER BY 
    "Transacciones" DESC, 
    "Zona cliente" ASC, 
    "Nombre Cliente" ASC;


-- =========================================================================
-- CASO 2: RESUMEN DE COMPRA
-- =========================================================================
INSERT INTO resumen_compra_avance_puntos (
    run_cliente,
    nombre_cliente,
    monto_compras_avances,
    categorizacion_cliente,
    puntos
)
SELECT 
    TO_CHAR(c.numrun, '09G999G999') || '-' || LOWER(c.dvrun) AS run_cliente,
    INITCAP(c.pnombre || ' ' || NVL(c.snombre, '') || ' ' || c.appaterno || NVL(' ' || c.apmaterno, '')) AS nombre_cliente,
    TO_CHAR(NVL(SUM(ttc.monto_total_transaccion), 0), '$99G999G999') AS monto_compras_avances,
    CASE 
        WHEN NVL(SUM(ttc.monto_total_transaccion), 0) BETWEEN 0 AND 99999 THEN 'SIN CATEGORIA'
        WHEN NVL(SUM(ttc.monto_total_transaccion), 0) BETWEEN 100000 AND 1000000 THEN 'BRONCE'
        WHEN NVL(SUM(ttc.monto_total_transaccion), 0) BETWEEN 100001 AND 4000000 THEN 'PLATA'
        WHEN NVL(SUM(ttc.monto_total_transaccion), 0) BETWEEN 4000001 AND 8000000 THEN 'SILVER'
        WHEN NVL(SUM(ttc.monto_total_transaccion), 0) BETWEEN 8000001 AND 15000000 THEN 'GOLD'
        ELSE 'PLATINUM'
    END AS categorizacion_cliente,
    0 AS puntos
FROM cliente c
JOIN tarjeta_cliente tc ON c.numrun = tc.numrun
LEFT JOIN transaccion_tarjeta_cliente ttc 
       ON tc.nro_tarjeta = ttc.nro_tarjeta 
      AND EXTRACT(YEAR FROM ttc.fecha_transaccion) = EXTRACT(YEAR FROM SYSDATE) - 1
WHERE EXTRACT(YEAR FROM c.fecha_inscripcion) BETWEEN EXTRACT(YEAR FROM SYSDATE) - 10 AND EXTRACT(YEAR FROM SYSDATE) - 1
GROUP BY 
    c.numrun,
    c.dvrun,
    c.pnombre,
    c.snombre,
    c.appaterno,
    c.apmaterno;

COMMIT;

-- Verificación del Caso 2 ordenada por nombre de cliente
SELECT * 
FROM resumen_compra_avance_puntos 
ORDER BY nombre_cliente ASC;


-- =========================================================================
-- CASO 3: CÁLCULO DE PUNTOS
-- =========================================================================
UPDATE resumen_compra_avance_puntos rcap
SET puntos = (
    SELECT ROUND((NVL(SUM(ttc.monto_total_transaccion), 0) / 10000) * 250)
    FROM cliente c
    JOIN tarjeta_cliente tc ON c.numrun = tc.numrun
    JOIN transaccion_tarjeta_cliente ttc ON tc.nro_tarjeta = ttc.nro_tarjeta
    WHERE TO_CHAR(c.numrun, '09G999G999') || '-' || LOWER(c.dvrun) = rcap.run_cliente
      AND EXTRACT(YEAR FROM ttc.fecha_transaccion) = EXTRACT(YEAR FROM SYSDATE) - 1
)
WHERE rcap.categorizacion_cliente <> 'SIN CATEGORIA'
  AND rcap.run_cliente IN (
      SELECT TO_CHAR(c2.numrun, '09G999G999') || '-' || LOWER(c2.dvrun)
      FROM cliente c2
      JOIN tarjeta_cliente tc2 ON c2.numrun = tc2.numrun
      WHERE tc2.cupo_compra >= 1000000
  );

COMMIT;

-- Verificación final del Caso 3
SELECT * 
FROM resumen_compra_avance_puntos 
ORDER BY nombre_cliente ASC;
