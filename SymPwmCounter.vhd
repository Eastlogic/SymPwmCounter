library IEEE;
use IEEE.std_logic_1164.all;
use IEEE.numeric_std.all;

-- Счетчик формирования симметричной ШИМ со структурной защитой Break
-- Без встроенного мертвого времени (требуется наружный формирователь !!! )
entity SymPwmCounter is
    generic (
        CntWidth      : integer := 12;    -- Разрядность счетчика по умолчанию
        CntTop        : integer := 4095;	-- Вершина счета после сброса (по умолчанию)
        ChNumber      : integer := 1;	 	-- Число каналов сравнения (1..16)
        BreakFltWidth : integer := 8;     -- Разрядность порога BreakFilter (1..8)
        BreakDiv      : integer := 64     -- Общий делитель Prescal (<=1 -> байпас, макс. 1023)
    );
    port (
        res, clk      : in  std_logic;
        strobe_top    : out std_logic;
        strobe_bot    : out std_logic;

        -- Входы аварии Break (по одному на канал)
        BreakIn       : in  std_logic_vector(ChNumber-1 downto 0);

        -- Комплементарные выходы ШИМ после защиты Break
        pwm_out_h     : out std_logic_vector(ChNumber-1 downto 0);
        pwm_out_l     : out std_logic_vector(ChNumber-1 downto 0);

        -- Процессорный интерфейс таймера (8-битная шина адреса, 32-битная шина данных)
        addr          : in  std_logic_vector(7 downto 0);
        wr_data       : in  std_logic_vector(31 downto 0);
        rd_data       : out std_logic_vector(31 downto 0);
        wr_en         : in  std_logic
    );
end entity;

architecture SymPwmCounter_arch of SymPwmCounter is

    component Prescal is
        generic (
					 DIVIDER : positive := 50
					 );
        port 	 (
					 res     : in  std_logic;
					 clk     : in  std_logic;
					 clk_out : out std_logic
					 );
    end component;

    component BreakFilter is
        generic (
					 FltWidth : integer := 8
					 );
        port 	 (
					 clk        : in  std_logic;
					 res        : in  std_logic;
					 flt_clk    : in  std_logic;
					 BreakIn    : in  std_logic;
					 flt_thresh : in  unsigned(FltWidth - 1 downto 0);
					 brk_en     : in  std_logic;
					 brk_clr    : in  std_logic;
					 brk_safe_h : in  std_logic;
					 brk_safe_l : in  std_logic;
					 brk_stat   : out std_logic;
					 pwm_in_h   : in  std_logic;
					 pwm_in_l   : in  std_logic;
					 pwm_out_h  : out std_logic;
					 pwm_out_l  : out std_logic
					 );
    end component;

    signal dir             : std_logic := '0';
    signal s_cnt           : unsigned(CntWidth-1 downto 0) := (others => '0');

    constant CTRL1_WR_MASK : std_logic_vector(31 downto 0) := x"00000001";
    signal s_ctrl1_reg     : std_logic_vector(31 downto 0) := (others => '0');
    signal s_cnt_status    : std_logic_vector(31 downto 0) := (others => '0');

    signal s_psc_wr_reg    : std_logic_vector(31 downto 0) := (others => '0');
    signal s_psc_active    : std_logic_vector(31 downto 0) := (others => '0');
    signal s_prescaler_cnt : unsigned(15 downto 0) := (others => '0');
    signal s_tick          : std_logic := '0';

    signal s_top_wr_reg    : unsigned(CntWidth-1 downto 0) := to_unsigned(CntTop, CntWidth);
    signal s_top_active    : unsigned(CntWidth-1 downto 0) := to_unsigned(CntTop, CntWidth);

    signal s_pwmout_inv_reg : std_logic_vector(31 downto 0) := (others => '0');

    signal s_strobe_bot    : std_logic := '0';
    signal s_strobe_top    : std_logic := '0';

    type cmpr_array_t is array (0 to ChNumber-1) of unsigned(CntWidth-1 downto 0);
    signal s_cmpr_wr_regs     : cmpr_array_t := (others => (others => '0'));
    signal s_cmpr_active_regs : cmpr_array_t := (others => (others => '0'));

    -- Пороги фильтра Break (0x70..0x7C, по 8 бит на канал)
    type brk_thrs_array_t is array (0 to 15) of unsigned(7 downto 0);
    signal s_brk_thrs_regs : brk_thrs_array_t := (others => (others => '0'));

    -- «Сырые» выходы ШИМ до врезки Break
    signal s_pwm_raw_h     : std_logic_vector(ChNumber-1 downto 0) := (others => '0');
    signal s_pwm_raw_l     : std_logic_vector(ChNumber-1 downto 0) := (others => '0');

    -- Итоговые выходы после BreakFilter
    signal s_pwm_brk_h     : std_logic_vector(ChNumber-1 downto 0);
    signal s_pwm_brk_l     : std_logic_vector(ChNumber-1 downto 0);

    -- Регистры и сигналы управления Break
    signal s_brk_en_reg    : std_logic_vector(15 downto 0) := (others => '0');
    signal s_brk_safe_reg  : std_logic_vector(31 downto 0) := (others => '0');
    signal s_brk_clr_pulse : std_logic_vector(ChNumber-1 downto 0) := (others => '0');
    signal s_brk_stat      : std_logic_vector(ChNumber-1 downto 0);

    -- Общий строб для всех экземпляров BreakFilter
    signal s_brk_psc_out   : std_logic;
    signal s_brk_flt_clk   : std_logic;

begin

    assert (ChNumber >= 1 and ChNumber <= 16)
        report "SymPwmCounter: ChNumber must be in 1..16"
        severity failure;

    assert (BreakFltWidth >= 1 and BreakFltWidth <= 8)
        report "SymPwmCounter: BreakFltWidth must be in 1..8"
        severity failure;

    assert (BreakDiv <= 1023)
        report "SymPwmCounter: BreakDiv exceeds 10-bit Prescal counter range (<= 1023)"
        severity failure;

    -- -------------------------------------------------------------------------
    -- Общий предделитель Prescal для фильтра Break (независим от EN таймера)
    -- -------------------------------------------------------------------------
    gen_brk_prescal_bypass : if BreakDiv <= 1 generate
        s_brk_flt_clk <= '1';
    end generate;

    gen_brk_prescal_inst : if BreakDiv > 1 generate
        u_brk_prescal : Prescal
            generic map (
                DIVIDER => BreakDiv
            )
            port map (
                res     => res,
                clk     => clk,
                clk_out => s_brk_psc_out
            );
        s_brk_flt_clk <= s_brk_psc_out;
    end generate;

    -- -------------------------------------------------------------------------
    -- Основной процесс шины, предделителя, счетчика и генерации ШИМ
    -- -------------------------------------------------------------------------
    process (res, clk)
        variable v_word : integer;
        variable v_base : integer;
    begin
        if res = '0' then
            s_cnt            <= (others => '0');
            dir              <= '0';
            s_strobe_bot     <= '0';
            s_strobe_top     <= '0';
            s_psc_wr_reg     <= (others => '0');
            s_psc_active     <= (others => '0');
            s_prescaler_cnt  <= (others => '0');
            s_tick           <= '0';
            s_top_wr_reg     <= to_unsigned(CntTop, CntWidth);
            s_top_active     <= to_unsigned(CntTop, CntWidth);
            s_ctrl1_reg      <= (others => '0');
            s_cnt_status     <= (others => '0');

            for i in 0 to ChNumber-1 loop
                s_cmpr_wr_regs(i)     <= (others => '0');
                s_cmpr_active_regs(i) <= (others => '0');
            end loop;

            for i in 0 to 15 loop
                s_brk_thrs_regs(i) <= (others => '0');
            end loop;

            s_pwmout_inv_reg <= (others => '0');
            s_pwm_raw_h      <= (others => '0');
            s_pwm_raw_l      <= (others => '0');

            s_brk_en_reg     <= (others => '0');
            s_brk_safe_reg   <= (others => '0');
            s_brk_clr_pulse  <= (others => '0');

        elsif rising_edge(clk) then
            -- Однотактный W1C-импульс гасим по умолчанию
            s_brk_clr_pulse <= (others => '0');
            v_word := to_integer(unsigned(addr(7 downto 2)));

            -- 1. Запись регистров по шине
            if wr_en = '1' then
                case v_word is
                    when 0 => -- 0x00: CNT_CTRL1
                        s_ctrl1_reg <= wr_data and CTRL1_WR_MASK;
                    when 1 => -- 0x04: CNT_PSC
                        s_psc_wr_reg <= wr_data;
                    when 2 => -- 0x08: CNT_TOP
                        s_top_wr_reg <= unsigned(wr_data(CntWidth-1 downto 0));
                    when 5 => -- 0x14: BRK_ENABLE[15:0]
                        s_brk_en_reg <= wr_data(15 downto 0);
                    when 6 => -- 0x18: BRK_SAFE_LEVEL[31:0] (2*i = L, 2*i+1 = H)
                        s_brk_safe_reg <= wr_data;
                    when 7 => -- 0x1C: BRK_STATUS_CLR[15:0] (W1C)
                        for i in 0 to ChNumber-1 loop
                            if wr_data(i) = '1' then
                                s_brk_clr_pulse(i) <= '1';
                            end if;
                        end loop;
                    when 10 => -- 0x28: CNT_PWMOUT_INV
                        s_pwmout_inv_reg <= wr_data;
                    when 28 | 29 | 30 | 31 => -- 0x70..0x7C: BRK_THRS
                        v_base := (v_word - 28) * 4;
                        s_brk_thrs_regs(v_base + 0) <= unsigned(wr_data(7 downto 0));
                        s_brk_thrs_regs(v_base + 1) <= unsigned(wr_data(15 downto 8));
                        s_brk_thrs_regs(v_base + 2) <= unsigned(wr_data(23 downto 16));
                        s_brk_thrs_regs(v_base + 3) <= unsigned(wr_data(31 downto 24));
                    when others =>
                        if v_word >= 12 and v_word < (12 + ChNumber) then
                            s_cmpr_wr_regs(v_word - 12) <= unsigned(wr_data(CntWidth-1 downto 0));
                        end if;
                end case;
            end if;

            -- 2. Обновление теневых регистров внизу счета
            if s_strobe_bot = '1' then
                s_top_active <= s_top_wr_reg;
                s_psc_active <= s_psc_wr_reg;
                for i in 0 to ChNumber-1 loop
                    s_cmpr_active_regs(i) <= s_cmpr_wr_regs(i);
                end loop;
            end if;

            -- 3. Сброс стробов
            s_strobe_top <= '0';
            s_strobe_bot <= '0';
            s_tick       <= '0';

            -- 4. Предделитель счета
            if s_ctrl1_reg(0) = '1' then
                if s_prescaler_cnt = unsigned(s_psc_active(15 downto 0)) then
                    s_prescaler_cnt <= (others => '0');
                    s_tick          <= '1';
                else
                    s_prescaler_cnt <= s_prescaler_cnt + 1;
                end if;
            else
                s_prescaler_cnt <= (others => '0');
            end if;

            -- 5-6. Симметричный счетчик и стробы
            if s_ctrl1_reg(0) = '1' and s_tick = '1' then
                if dir = '0' and s_cnt < s_top_active then
                    s_cnt <= s_cnt + 1;
                elsif dir = '0' and s_cnt = s_top_active then
                    dir   <= '1';
                    s_cnt <= s_cnt - 1;
                elsif dir = '1' and s_cnt > 0 then
                    s_cnt <= s_cnt - 1;
                elsif dir = '1' and s_cnt = 0 then
                    dir   <= '0';
                    s_cnt <= s_cnt + 1;
                end if;

                s_cnt_status(0) <= dir;

                if dir = '0' and s_cnt = (s_top_active - 1) then
                    s_strobe_top <= '1';
                end if;
                if dir = '1' and s_cnt = 1 then
                    s_strobe_bot <= '1';
                end if;
            end if;

            -- 7. Сырые выходы ШИМ до врезки BreakFilter
            for i in 0 to ChNumber-1 loop
                if s_cnt < s_cmpr_active_regs(i) then
                    s_pwm_raw_l(i) <= '1' xor s_pwmout_inv_reg(2 * i);
                    s_pwm_raw_h(i) <= '0' xor s_pwmout_inv_reg(2 * i + 1);
                else
                    s_pwm_raw_l(i) <= '0' xor s_pwmout_inv_reg(2 * i);
                    s_pwm_raw_h(i) <= '1' xor s_pwmout_inv_reg(2 * i + 1);
                end if;
            end loop;
        end if;
    end process;

    -- -------------------------------------------------------------------------
    -- Структурное встраивание BreakFilter на каждый канал
    -- -------------------------------------------------------------------------
    gen_break_cells : for i in 0 to ChNumber-1 generate
        u_break : BreakFilter
            generic map (
                FltWidth => BreakFltWidth
            )
            port map (
                clk        => clk,
                res        => res,
                flt_clk    => s_brk_flt_clk,
                BreakIn    => BreakIn(i),
                flt_thresh => s_brk_thrs_regs(i)(BreakFltWidth - 1 downto 0),
                brk_en     => s_brk_en_reg(i),
                brk_clr    => s_brk_clr_pulse(i),
                brk_safe_l => s_brk_safe_reg(2 * i),
                brk_safe_h => s_brk_safe_reg(2 * i + 1),
                brk_stat   => s_brk_stat(i),
                pwm_in_h   => s_pwm_raw_h(i),
                pwm_in_l   => s_pwm_raw_l(i),
                pwm_out_h  => s_pwm_brk_h(i),
                pwm_out_l  => s_pwm_brk_l(i)
            );
    end generate;

    strobe_top <= s_strobe_top;
    strobe_bot <= s_strobe_bot;
    pwm_out_h  <= s_pwm_brk_h;
    pwm_out_l  <= s_pwm_brk_l;

    -- -------------------------------------------------------------------------
    -- Чтение регистров
    -- -------------------------------------------------------------------------
    process (addr, s_ctrl1_reg, s_psc_wr_reg, s_top_active, s_cnt, s_cnt_status,
             s_pwmout_inv_reg, s_brk_en_reg, s_brk_safe_reg, s_brk_stat, s_brk_thrs_regs)
        variable v_word : integer;
        variable v_base : integer;
    begin
        rd_data <= (others => '0');
        v_word  := to_integer(unsigned(addr(7 downto 2)));

        case v_word is
            when 0  => rd_data <= s_ctrl1_reg;
            when 1  => rd_data <= s_psc_wr_reg;
            when 2  => rd_data(CntWidth-1 downto 0) <= std_logic_vector(s_top_active);
            when 3  => rd_data(CntWidth-1 downto 0) <= std_logic_vector(s_cnt);
            when 4  => rd_data <= s_cnt_status;
            when 5  => rd_data(15 downto 0) <= s_brk_en_reg;
            when 6  => rd_data <= s_brk_safe_reg;
            when 7  => rd_data(ChNumber-1 downto 0) <= s_brk_stat;
            when 10 => rd_data <= s_pwmout_inv_reg;
            when 28 | 29 | 30 | 31 =>
                v_base := (v_word - 28) * 4;
                rd_data(7 downto 0)   <= std_logic_vector(s_brk_thrs_regs(v_base + 0));
                rd_data(15 downto 8)  <= std_logic_vector(s_brk_thrs_regs(v_base + 1));
                rd_data(23 downto 16) <= std_logic_vector(s_brk_thrs_regs(v_base + 2));
                rd_data(31 downto 24) <= std_logic_vector(s_brk_thrs_regs(v_base + 3));
            when others => null;
        end case;
    end process;

end architecture;