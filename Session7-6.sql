CREATE DATABASE Hospital_DB;
CREATE SCHEMA HDB;
CREATE TABLE HDB.patients (
         patient_id SERIAL PRIMARY KEY,
         full_name VARCHAR(100) NOT NULL,
         phone VARCHAR(20) UNIQUE,
         city VARCHAR(50),
         symptoms TEXT[]  -- Mảng lưu các triệu chứng (ví dụ: {"sốt", "ho", "đau đầu"})
);

-- 4. Tạo bảng doctors (bác sĩ)
CREATE TABLE HDB.doctors (
        doctor_id SERIAL PRIMARY KEY,
        full_name VARCHAR(100) NOT NULL,
        department VARCHAR(50) NOT NULL  -- Khoa: Nội, Ngoại, Nhi, Tim mạch...
);

-- 5. Tạo bảng appointments (lịch hẹn khám)
CREATE TABLE HDB.appointments (
         appointment_id SERIAL PRIMARY KEY,
         patient_id INT REFERENCES HDB.patients(patient_id) ON DELETE CASCADE,
         doctor_id INT REFERENCES HDB.doctors(doctor_id) ON DELETE CASCADE,
         appointment_date DATE DEFAULT CURRENT_DATE,
         diagnosis VARCHAR(200),  -- Chẩn đoán bệnh
         fee NUMERIC(10,2) CHECK (fee >= 0)  -- Phí khám, không âm
);

INSERT INTO HDB.patients (full_name, phone, city, symptoms) VALUES
        ('Nguyễn Thị Hương', '0981234567', 'Hà Nội', ARRAY['Sốt', 'Ho', 'Mệt mỏi']),
        ('Trần Văn Minh', '0972345678', 'Hồ Chí Minh', ARRAY['Đau đầu', 'Chóng mặt']),
        ('Lê Thị Lan', '0963456789', 'Đà Nẵng', ARRAY['Đau bụng', 'Buồn nôn']),
        ('Phạm Văn Tuấn', '0954567890', 'Hải Phòng', ARRAY['Khó thở', 'Tức ngực']),
        ('Hoàng Thị Mai', '0945678901', 'Cần Thơ', ARRAY['Đau họng', 'Sổ mũi', 'Hắt hơi']);

INSERT INTO HDB.doctors (full_name, department) VALUES
        ('BS. Nguyễn Văn An', 'Khoa Nội tổng hợp'),
        ('BS. Trần Thị Bình', 'Khoa Nhi'),
        ('BS. Lê Văn Cường', 'Khoa Tim mạch'),
        ('BS. Phạm Thị Dung', 'Khoa Tai - Mũi - Họng'),
        ('BS. Hoàng Văn Đức', 'Khoa Thần kinh');


INSERT INTO HDB.appointments (patient_id, doctor_id, appointment_date, diagnosis, fee) VALUES
-- Bệnh nhân Hương (ID 1)
        (1, 1, '2025-03-01', 'Cảm cúm thông thường', 200000),
        (1, 2, '2025-03-15', 'Viêm họng cấp', 250000),

        -- Bệnh nhân Minh (ID 2)
        (2, 5, '2025-03-02', 'Rối loạn tiền đình', 350000),
        (2, 5, '2025-03-20', 'Tái khám - đáp ứng tốt', 300000),

        -- Bệnh nhân Lan (ID 3)
        (3, 1, '2025-03-05', 'Viêm dạ dày', 250000),
        (3, 1, '2025-03-19', 'Tái khám - hết đau bụng', 200000),

        -- Bệnh nhân Tuấn (ID 4)
        (4, 3, '2025-03-08', 'Rối loạn nhịp tim', 500000),
        (4, 3, '2025-03-22', 'Kiểm tra lại ECG', 450000),

        -- Bệnh nhân Mai (ID 5)
        (5, 4, '2025-03-10', 'Viêm mũi dị ứng', 220000),
        (5, 4, '2025-03-25', 'Viêm xoang cấp', 280000);


---2. Tạo Index để tăng tốc truy vấn:
---a. B-tree: tìm bệnh nhân theo số điện thoại (phone)
CREATE INDEX idx_patients_phone_btree ON HDB.patients USING BTREE (phone);
EXPLAIN ANALYZE SELECT * FROM HDB.patients WHERE phone = '0981234567';

---b. Hash: tìm bệnh nhân theo city
CREATE INDEX idx_patients_city_hash ON HDB.patients USING HASH (city);
EXPLAIN ANALYZE SELECT * FROM HDB.patients WHERE city = 'Hà Nội';

---c. GIN: tìm bệnh nhân theo từ khóa trong mảng symptoms
CREATE INDEX idx_patients_symptoms_gin ON HDB.patients USING GIN (symptoms);
EXPLAIN ANALYZE SELECT * FROM HDB.patients WHERE symptoms @> ARRAY['Sốt'];


---d. GiST: tìm cuộc hẹn theo khoảng phí (fee)
CREATE INDEX idx_appointments_fee_gist ON HDB.appointments USING GIST (fee);
EXPLAIN ANALYZE SELECT * FROM HDB.appointments WHERE fee BETWEEN 200000 AND 400000;

---3. Tạo Clustered Index trên bảng appointments theo ngày khám
CREATE INDEX idx_appointments_date_cluster ON HDB.appointments (appointment_date);
CLUSTER HDB.appointments USING idx_appointments_date_cluster;

SELECT
    schemaname,
    tablename,
    indexname,
    -- Kiểm tra index này có phải là cluster index không
    EXISTS (
        SELECT 1
        FROM pg_class c
                 JOIN pg_index i ON i.indrelid = c.oid
        WHERE c.relname = tablename
          AND c.relnamespace = n.oid
          AND i.indisclustered = true
          AND i.indexrelid = (
            SELECT oid FROM pg_class WHERE relname = indexname
        )
    ) AS is_clustered
FROM pg_indexes i
         JOIN pg_namespace n ON n.nspname = i.schemaname
WHERE tablename = 'appointments'
  AND indexname = 'idx_appointments_date_cluster';


---4.

CREATE VIEW view_kham_benh AS
SELECT
    p.patient_id AS ma_bn,
    p.full_name AS ten_bn,
    d.doctor_id AS ma_bs,
    d.full_name AS ten_bs,
    a.fee AS phi_kham
FROM HDB.appointments a
         JOIN HDB.patients p ON a.patient_id = p.patient_id
         JOIN HDB.doctors d ON a.doctor_id = d.doctor_id;
-- View 1: Tổng phí khám theo từng bệnh nhân
SELECT
    ma_bn,
    ten_bn,
    SUM(phi_kham) AS tong_phi_kham
FROM view_kham_benh
GROUP BY ma_bn, ten_bn
ORDER BY tong_phi_kham DESC
LIMIT 3;


-- View 2: Thống kê lượt khám theo bác sĩ
SELECT
    ma_bs,
    ten_bs,
    COUNT(*) AS tong_luot_kham
FROM view_kham_benh
GROUP BY ma_bs, ten_bs
ORDER BY tong_luot_kham DESC;

----5
CREATE VIEW v_patient_city AS
SELECT patient_id, full_name, city
FROM HDB.patients
        WITH CHECK OPTION;

UPDATE v_patient_city
SET city = 'Đà Nẵng'
WHERE patient_id = 1;


SELECT * FROM HDB.patients ORDER BY patient_id;
SELECT * FROM v_patient_city ORDER BY patient_id;



