-- =========================================================================
-- CASO 1: BONIFICACIÓN DE TRABAJADORES ("SpaceLive" Producciones)
-- =========================================================================

-- 1. Creación de sinónimos privados requeridos
CREATE OR REPLACE SYNONYM syn_trabajador FOR trabajador;
CREATE OR REPLACE SYNONYM syn_bono_antiguedad FOR bono_antiguedad;
CREATE OR REPLACE SYNONYM syn_tickets_concierto FOR tickets_concierto;

-- 2. Inserción en DETALLE_BONIFICACIONES_TRABAJADOR usando secuencia SEQ_DET_BONIF
INSERT INTO detalle_bonificaciones_trabajador (
    num,
    rut,
    nombre_trabajador,
    sueldo_base,
    num_ticket,
    direccion,
    sistema_salud,
    monto,
    bonif_x_ticket,
    simulacion_x_ticket,
    simulacion_antiguedad
)
SELECT 
    seq_det_bonif.NEXTVAL AS num,
    t.numrut || '-' || UPPER(t.dvrut) AS rut,
    INITCAP(t.nombre || ' ' || t.appaterno || NVL(' ' || t.apmaterno, '')) AS nombre_trabajador,
    TO_CHAR(t.sueldo_base, '$99G999G999') AS sueldo_base,
    NVL(TO_CHAR(tc.nro_ticket), 'No hay info') AS num_ticket,
    INITCAP(t.direccion) AS direccion,
    UPPER(i.nombre_isapre) AS sistema_salud,
    TO_CHAR(NVL(tc.monto_ticket, 0), '$99G999G999') AS monto,
    TO_CHAR(
        ROUND(
            CASE 
                WHEN NVL(tc.monto_ticket, 0) <= 50000 THEN 0
                WHEN tc.monto_ticket > 50000 AND tc.monto_ticket <= 100000 THEN tc.monto_ticket * 0.05
                ELSE tc.monto_ticket * 0.07
            END
        ), '$99G999G999'
    ) AS bonif_x_ticket,
    TO_CHAR(
        ROUND(
            t.sueldo_base + 
            CASE 
                WHEN NVL(tc.monto_ticket, 0) <= 50000 THEN 0
                WHEN tc.monto_ticket > 50000 AND tc.monto_ticket <= 100000 THEN tc.monto_ticket * 0.05
                ELSE tc.monto_ticket * 0.07
            END
        ), '$99G999G999'
    ) AS simulacion_x_ticket,
    TO_CHAR(
        ROUND(t.sueldo_base * (1 + NVL(ba.porcentaje, 0))),
        '$99G999G999'
    ) AS simulacion_antiguedad
FROM syn_trabajador t
JOIN isapre i ON t.cod_isapre = i.cod_isapre
LEFT JOIN syn_tickets_concierto tc ON t.numrut = tc.numrut_t
LEFT JOIN syn_bono_antiguedad ba 
       ON TRUNC(MONTHS_BETWEEN(SYSDATE, t.fecing) / 12) BETWEEN ba.limite_inferior AND ba.limite_superior
WHERE i.porc_descto_isapre > 4
  AND TRUNC(MONTHS_BETWEEN(SYSDATE, t.fecnac) / 12) < 50;

COMMIT;

-- 3. Consulta de verificación según formato de la Figura 3
SELECT *
FROM detalle_bonificaciones_trabajador
ORDER BY monto DESC, nombre_trabajador ASC;


-- =========================================================================
-- CASO 2: VISTAS Y OPTIMIZACIÓN DE CONSULTAS
-- =========================================================================

-- -------------------------------------------------------------------------
-- ETAPA 1: Vista V_AUMENTOS_ESTUDIOS
-- -------------------------------------------------------------------------

-- 1. Creación de 2 sinónimos privados adicionales
CREATE OR REPLACE SYNONYM syn_bono_escolar FOR bono_escolar;
CREATE OR REPLACE SYNONYM syn_tipo_trabajador FOR tipo_trabajador;

-- 2. Creación de la vista V_AUMENTOS_ESTUDIOS
CREATE OR REPLACE VIEW v_aumentos_estudios AS
SELECT 
    TO_CHAR(t.numrut, '99G999G999') AS rut_trabajador,
    INITCAP(t.nombre || ' ' || t.appaterno || NVL(' ' || t.apmaterno, '')) AS trabajador,
    UPPER(be.descrip) AS descrip,
    LPAD(TO_CHAR(be.porc_bono), 7, '0') AS pct_estudios,
    t.sueldo_base AS sueldo_actual,
    ROUND(t.sueldo_base * (be.porc_bono / 100)) AS aumento,
    TO_CHAR(
        ROUND(t.sueldo_base + (t.sueldo_base * (be.porc_bono / 100))),
        '$99G999G999'
    ) AS sueldo_aumentado
FROM syn_trabajador t
JOIN syn_bono_escolar be ON t.id_escolaridad_t = be.id_escolar
JOIN syn_tipo_trabajador tt ON t.id_categoria_t = tt.id_categoria
WHERE UPPER(tt.desc_categoria) = 'CAJERO'
   OR t.numrut IN (
       SELECT numrut_t
       FROM asignacion_familiar
       GROUP BY numrut_t
       HAVING COUNT(numrut_carga) IN (1, 2)
   );

-- 3. Consulta de verificación de la vista según Figura 5
SELECT * 
FROM v_aumentos_estudios 
ORDER BY 4 ASC, 1 ASC;


-- -------------------------------------------------------------------------
-- ETAPA 2: Optimización de consultas mediante Índices
-- -------------------------------------------------------------------------

-- 1. Índice B-Tree tradicional para búsquedas directas por apellido materno (Figura 8)
CREATE INDEX idx_trabajador_apm 
ON trabajador (apmaterno);

-- 2. Índice basado en función (Function-Based Index) para búsquedas con UPPER (Figura 9)
CREATE INDEX idx_trabajador_apm_2 
ON trabajador (UPPER(apmaterno));
