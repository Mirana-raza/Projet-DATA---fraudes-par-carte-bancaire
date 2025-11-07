/************************************************************
  PROJET   : Détection de fraude par carte bancaire
  AUTEUR   : Mirana Razanatsialonina
  OBJECTIF : Extraction, Nettoyage et Préparation des données
  BASE     : fraud_db
  TABLE    : fraud_data
************************************************************/

/* =========================================================
   1. Création de la base & chargement initial
========================================================= */
CREATE DATABASE fraud_db;
USE fraud_db;

/* 
Les données proviennent de deux fichiers CSV (fraudTrain / fraudTest).
Fusion et envoi dans MySQL réalisés via Python + pymysql :

import pandas as pd
from sqlalchemy import create_engine

df_train = pd.read_csv("fraudTrain.csv")
df_test  = pd.read_csv("fraudTest.csv")
df_all   = pd.concat([df_train, df_test], ignore_index=True)

engine = create_engine('mysql+pymysql://root:mdp@localhost/fraud_db')
df_all.to_sql('fraud_data', con=engine, if_exists='append', index=False)
*/

-- Vérification du chargement
SELECT 
	COUNT(*) AS total_rows 
FROM 
	fraud_data;
    
SELECT * 
FROM fraud_data LIMIT 10;

/* =========================================================
   2. Vérification de la structure et nettoyage initial
========================================================= */

-- Description de la table
DESCRIBE fraud_data;

-- Suppression colonnes inutiles
ALTER TABLE fraud_data DROP COLUMN `Unnamed: 0`;

-- Vérification des doublons sur clé transactionnelle
SELECT 
	trans_num, 
    COUNT(*) AS occurrence
FROM 
	fraud_data
GROUP BY 
	trans_num
HAVING 
	COUNT(*) > 1;

-- Vérification des valeurs nulles
SELECT 
    SUM(CASE WHEN trans_date_trans_time IS NULL THEN 1 ELSE 0 END) AS null_trans_date_trans_time,
    SUM(CASE WHEN cc_num_hash IS NULL THEN 1 ELSE 0 END) AS null_cc_num_hash,
    SUM(CASE WHEN merchant IS NULL THEN 1 ELSE 0 END) AS null_merchant,
    SUM(CASE WHEN category IS NULL THEN 1 ELSE 0 END) AS null_category,
    SUM(CASE WHEN amt IS NULL THEN 1 ELSE 0 END) AS null_amt,
    SUM(CASE WHEN gender IS NULL THEN 1 ELSE 0 END) AS null_gender,
    SUM(CASE WHEN city IS NULL THEN 1 ELSE 0 END) AS null_city,
    SUM(CASE WHEN state IS NULL THEN 1 ELSE 0 END) AS null_state,
    SUM(CASE WHEN lat IS NULL THEN 1 ELSE 0 END) AS null_lat,
    SUM(CASE WHEN `long` IS NULL THEN 1 ELSE 0 END) AS null_long,
    SUM(CASE WHEN city_pop IS NULL THEN 1 ELSE 0 END) AS null_city_pop,
    SUM(CASE WHEN job IS NULL THEN 1 ELSE 0 END) AS null_job,
    SUM(CASE WHEN dob IS NULL THEN 1 ELSE 0 END) AS null_dob,
    SUM(CASE WHEN trans_num IS NULL THEN 1 ELSE 0 END) AS null_trans_num,
    SUM(CASE WHEN unix_time IS NULL THEN 1 ELSE 0 END) AS null_unix_time,
    SUM(CASE WHEN merch_lat IS NULL THEN 1 ELSE 0 END) AS null_merch_lat,
    SUM(CASE WHEN merch_long IS NULL THEN 1 ELSE 0 END) AS null_merch_long,
    SUM(CASE WHEN is_fraud IS NULL THEN 1 ELSE 0 END) AS null_is_fraud
FROM fraud_data;

-- Nombre de clients distincts
------------------------------------
SELECT
	COUNT(DISTINCT cc_num_hash)
FROM
	fraud_data;

-- Nombre de commerçants distincts
------------------------------------
SELECT
	COUNT(DISTINCT merchant)
FROM
	fraud_data;
    

/* =========================================================
   3. Anonymisation & Sécurisation
========================================================= */
SET SQL_SAFE_UPDATES = 0; -- Désactiver temporairement le safe mode, une sécurité activée par défaut pour éviter d'écraser toute la table par erreur.

ALTER TABLE 
	fraud_data  
ADD COLUMN 
	cc_num_hash CHAR(32); -- Ajouter une colonne pour le hash

UPDATE fraud_data
SET cc_num_hash = MD5(cc_num); -- Remplir avec le hash du numéro de carte. Dans le milieu bancaire, ce hash servirait à lier les transactions entre elles sans exposer les données brutes

ALTER TABLE fraud_data
DROP COLUMN cc_num,
DROP COLUMN `first`,
DROP COLUMN `last`,
DROP COLUMN street,
DROP zip;

SET SQL_SAFE_UPDATES = 1; -- Réactiver le safe mode


/* =========================================================
   4. Vérifications de cohérence
========================================================= */
-- Montants négatifs ou nuls
SELECT 
	COUNT(*) AS invalid_amounts 
FROM 
	fraud_data 
WHERE 
	amt <= 0;

-- Montants élevés (5 000–10 000 USD (seuil analytique))
SELECT  -- Volume total 5 000–10 000 USD
  COUNT(*) AS high_amounts_5k_10k
FROM 
	fraud_data
WHERE 
	amt >= 5000 AND amt <= 10000;

SELECT -- Répartition par catégorie (avec totaux et fraudes)
  category,
  COUNT(*)                AS total_trx,
  SUM(is_fraud)           AS fraud_count,
  ROUND(SUM(is_fraud) * 100.0 / COUNT(*), 2) AS fraud_rate_pct
FROM 
	fraud_data
WHERE 
	amt >= 5000 AND amt <= 10000
GROUP BY 
	category
ORDER BY 
	total_trx DESC;

SELECT -- Poids dans l’ensemble du dataset
  SUM(CASE WHEN amt >= 5000 AND amt <= 10000 THEN 1 ELSE 0 END) AS high_trx_5k_10k,
  COUNT(*)                                                       AS total_trx,
  ROUND(SUM(CASE WHEN amt >= 5000 AND amt <= 10000 THEN 1 ELSE 0 END) * 100.0 / COUNT(*), 5) AS pct_5k_10k
FROM 
	fraud_data;
    
-- Montants > 10 000 USD (seuil réglementaire AML/KYC)
SELECT -- Volume total
  COUNT(*) AS very_high_amounts_gt_10k
FROM 
	fraud_data
WHERE 
	amt > 10000;

SELECT -- Répartition par catégorie (avec totaux et fraudes)
  category,
  COUNT(*)                AS total_trx,
  SUM(is_fraud)           AS fraud_count,
  ROUND(SUM(is_fraud) * 100.0 / COUNT(*), 2) AS fraud_rate_pct
FROM 
	fraud_data
WHERE 
	amt > 10000
GROUP BY 
	category
ORDER BY 
	total_trx DESC;

SELECT -- Poids dans l’ensemble du dataset
  SUM(CASE WHEN amt > 10000 THEN 1 ELSE 0 END) AS high_trx_gt_10k,
  COUNT(*)                                      AS total_trx,
  ROUND(SUM(CASE WHEN amt > 10000 THEN 1 ELSE 0 END) * 100.0 / COUNT(*), 5) AS pct_gt_10k
FROM 
	fraud_data;

-- Dates de naissance incohérentes
SELECT 
	COUNT(*) AS underage_clients
FROM 
	fraud_data
WHERE 
	TIMESTAMPDIFF(YEAR, dob, trans_date_trans_time) < 18;

SELECT 
	COUNT(*) AS overage_clients
FROM 
	fraud_data
WHERE 
	TIMESTAMPDIFF(YEAR, dob, trans_date_trans_time) > 100;


-- Coordonnées géographiques hors bornes
SELECT COUNT(*) AS invalid_coords
FROM fraud_data
WHERE lat NOT BETWEEN -90 AND 90
   OR `long` NOT BETWEEN -180 AND 180
   OR merch_lat NOT BETWEEN -90 AND 90
   OR merch_long NOT BETWEEN -180 AND 180;

/* =========================================================
   5. Transformations temporelles
========================================================= */
-- Ajouter colonnes séparées pour la date et l’heure
ALTER TABLE 
	fraud_data
ADD COLUMN 
	trans_date DATE,
ADD COLUMN 
	trans_time TIME;

SET SQL_SAFE_UPDATES = 0; 

UPDATE 
	fraud_data
SET 
    trans_date = DATE(trans_date_trans_time),
    trans_time = TIME(trans_date_trans_time);

SET SQL_SAFE_UPDATES = 1;


/* =========================================================
   6. Analyses exploratoires SQL
========================================================= */

-- Nombre de fraude
SELECT
	SUM(is_fraud) AS fraud_number
FROM
	fraud_data;

-- Taux global de fraude
SELECT 
    is_fraud,
	COUNT(*) AS total_trx,
	ROUND(COUNT(*) * 100.0 / (SELECT COUNT(*) FROM fraud_data), 2) AS pct_trx,
	ROUND(SUM(amt), 2)  AS total_amount
FROM 
	fraud_data
GROUP BY 
	is_fraud;


-- Montants des transactions légitimes et transactions frauduleuses
SELECT
	is_fraud,
    ROUND(SUM(amt),2) as trx_amt,
    ROUND((SUM(amt)*100/(SELECT SUM(amt) FROM fraud_data)),2) AS fraud_rate_amt
FROM
	fraud_data
GROUP BY
	1
ORDER BY
	trx_amt DESC;

-- Répartition par genre
SELECT 
	gender, 
	SUM(is_fraud) AS fraud_count,
	COUNT(*) AS total_trx,
	ROUND(SUM(is_fraud)/ COUNT(*), 4) AS fraud_rate
FROM fraud_data
GROUP BY gender;


-- Fraudes par commerçant :
SELECT 
	merchant,
    category,
    COUNT(*) AS total_trx,
    SUM(is_fraud) AS fraud_count
FROM 
	fraud_data
GROUP BY 
	1,
    2
ORDER BY 
	fraud_count DESC;

-- Répartition par tranche de montant
SELECT CASE 
         WHEN amt < 50 THEN '<50'
         WHEN amt < 200 THEN '50-200'
         WHEN amt < 500 THEN '200-500'
         WHEN amt < 1000 THEN '500-1000'
         WHEN amt < 5000 THEN '1000-5000'
         WHEN amt < 10000 THEN '5000-10000'
         ELSE '10000+'
       END AS amount_range,
       COUNT(*) AS fraud_count
FROM 
	fraud_data
WHERE 
	is_fraud = 1
GROUP BY 
	amount_range
ORDER BY 
	fraud_count DESC;
    
    
-- Fraudes par tranche d’âge :
SELECT 
    CASE 
        WHEN TIMESTAMPDIFF(YEAR, dob, trans_date_trans_time) < 18 THEN 'Teen'
        WHEN TIMESTAMPDIFF(YEAR, dob, trans_date_trans_time) < 25 THEN 'Young Adult'
        WHEN TIMESTAMPDIFF(YEAR, dob, trans_date_trans_time) < 35 THEN 'Adult'
        WHEN TIMESTAMPDIFF(YEAR, dob, trans_date_trans_time) < 50 THEN 'Middle-aged'
        WHEN TIMESTAMPDIFF(YEAR, dob, trans_date_trans_time) < 65 THEN 'Senior'
        ELSE 'Elderly'
    END AS age_group,
    COUNT(*) AS fraud_count
FROM 
    fraud_data
WHERE 
    is_fraud = 1
GROUP BY 
    age_group
ORDER BY 
    fraud_count DESC;

    
-- Fraudes par heure
SELECT 
	HOUR(trans_time) AS hour,
	SUM(is_fraud)  AS fraud_count,
	ROUND(SUM(is_fraud) * 100.0 / COUNT(*), 2) AS fraud_rate
FROM 
	fraud_data
GROUP BY 
	HOUR(trans_time)
ORDER BY 
	hour;


-- f) Fraudes par état :
SELECT
	state,
	city,
    SUM(is_fraud) AS fraud_number,
    COUNT(*) AS trans_count
FROM
	fraud_data
GROUP BY 
	1,
    2
ORDER BY
	1;
    

-- Évolution temporelle (par mois)
WITH monthly_stats AS (
  SELECT DATE_FORMAT(trans_date, '%Y-%m') AS month,
         COUNT(*) AS total_trx,
         SUM(is_fraud) AS fraud_count
  FROM fraud_data
  GROUP BY month
)
SELECT 
	month, 
    fraud_count, 
    total_trx,
	ROUND(fraud_count * 100.0 / total_trx, 2) AS fraud_rate
FROM 
	monthly_stats
ORDER BY 
	month;

------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------
------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------

