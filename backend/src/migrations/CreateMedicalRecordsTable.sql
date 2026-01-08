-- Tạo bảng MedicalRecords để lưu hồ sơ bệnh nhân
IF NOT EXISTS (SELECT 1 FROM INFORMATION_SCHEMA.TABLES WHERE TABLE_NAME = 'MedicalRecords')
BEGIN
    CREATE TABLE MedicalRecords (
        id INT IDENTITY(1,1) PRIMARY KEY,
        patientId INT NOT NULL,
        doctorId INT NOT NULL,
        appointmentId INT NULL,
        
        -- Thông tin khám bệnh
        chiefComplaint NVARCHAR(500) NULL,
        symptoms NVARCHAR(MAX) NULL,
        diagnosis NVARCHAR(MAX) NULL,
        treatment NVARCHAR(MAX) NULL,
        prescription NVARCHAR(MAX) NULL,
        notes NVARCHAR(MAX) NULL,
        attachments NVARCHAR(MAX) NULL,
        
        -- Thông tin khám
        visitDate DATETIME2 NOT NULL,
        visitType NVARCHAR(50) NULL,
        
        -- Thông tin bác sĩ
        doctorName NVARCHAR(255) NULL,
        doctorSpecialty NVARCHAR(255) NULL,
        
        createdAt DATETIME2 NOT NULL DEFAULT SYSUTCDATETIME(),
        updatedAt DATETIME2 NOT NULL DEFAULT SYSUTCDATETIME()
    );
    
    -- Tạo index để tối ưu truy vấn
    CREATE INDEX IX_MedicalRecords_PatientId ON MedicalRecords(patientId);
    CREATE INDEX IX_MedicalRecords_DoctorId ON MedicalRecords(doctorId);
    CREATE INDEX IX_MedicalRecords_AppointmentId ON MedicalRecords(appointmentId);
    CREATE INDEX IX_MedicalRecords_VisitDate ON MedicalRecords(visitDate DESC);
END

